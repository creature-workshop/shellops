#!/usr/bin/env bats

# The trace map (lib/testing/trace/map.sh): recording every test of a
# file-keyed suite under the tracer, each in a fresh process. Every case
# needs strace and skips where the host cannot trace.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/trace/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"

  @is_true "$(testing__adapter_registered ttt)" || testing__register_adapter ttt
  @is_true "$(testing__adapter_registered ppp)" || testing__register_adapter ppp

  # The command the map runs one test file with, standing in for `ops test
  # suite <name> <file>`: it hands the spec to the stand-in framework, the
  # runner whose reads are the test's, and exits as that does.
  RUNNER="$SHELLOPS_DIR/lib/testing/trace/runner.fixture.sh"
  export RUNNER
  RUN_ONE="$TEST_TMP/run-one"
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
sh "$RUNNER" "$2"
exit $?
SH
  chmod +x "$RUN_ONE"
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

# A file-keyed stub runner, registered so its suite is traceable; the map
# runs a test file through RUN_ONE, never through the runner in this shell.
ttt_run_selected() { :; }
ttt_run_all() { :; }
ttt_suite_schema() { __stub_suite_schema ttt; }
ttt_suite_defaults() { echo '{"runner":"ttt","root":"spec","glob":"*.spec"}'; }

# A package-keyed stub runner, which the trace leaves alone.
ppp_run_selected() { :; }
ppp_run_all() { :; }
ppp_suite_schema() { __stub_suite_schema ppp; }
ppp_suite_defaults() { echo '{"runner":"ppp"}'; }
ppp_escape_key() { printf 'package\n'; }

__stub_suite_schema() {
  printf '%s' '{
    "type": "object",
    "required": ["runner"],
    "properties": {
      "runner": { "const": "'"$1"'" },
      "root": { "type": "string" },
      "glob": { "type": "string" }
    },
    "additionalProperties": false
  }'
}

# The array at <path> of <struct>, on one line.
array_at() {
  @get __array_at__value "$1" "$2"
  @compact __array_at__out "$__array_at__value"
  println "$__array_at__out"
}

# Commits every file under lib and spec as one commit and prints its sha. The
# repository is given an identity of its own, since a runner has none.
commit_proj() {
  git -C "$TEST_PROJ" config user.email t@t
  git -C "$TEST_PROJ" config user.name t
  git -C "$TEST_PROJ" add -A lib spec
  git -C "$TEST_PROJ" commit -q -m "$1"
  git -C "$TEST_PROJ" rev-parse HEAD
}

# An entry traced at <commit> for a spec that read <source>, as one line.
entry_at() {
  printf '{"commit":%s,"status":"passed","reads":["%s","%s"],"probes":[],"execs":["cat","head","sed"],"connects":[]}' "$1" "$2" "$3"
}

# A map recorded at <commit> holding the entries given as "<file>=<entry>".
map_with() {
  __map_with__commit="$1"
  shift
  @obj __map_with__tests
  for __map_with__pair in "$@"; do
    @set __map_with__tests "$__map_with__tests" ".\"${__map_with__pair%%=*}\"" "${__map_with__pair#*=}"
  done
  @obj __map_with__unit '.runner' '"ttt"' '.tests' "$__map_with__tests"
  @obj __map_with__suites '.unit' "$__map_with__unit"
  @obj __map_with__out \
    '.commit' "$__map_with__commit" \
    '.recorded_at' '"2026-09-18T20:00:00Z"' \
    '.tracer' '"strace"' \
    '.suites' "$__map_with__suites"
  println "$__map_with__out"
}

@test "map: records every file of a file-keyed suite on its own, and leaves a package-keyed suite out" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'y\n' > "$TEST_PROJ/lib/b.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'lib/b.sh\n0\n' > "$TEST_PROJ/spec/b.spec"
  track_files lib spec
  cd "$TEST_PROJ"

  suites="$(testing__effective_suites '{"unit":{"runner":"ttt"},"crate":{"runner":"ppp"}}')"
  run --separate-stderr testing__trace__map "$suites" "" "" "$RUN_ONE"
  assert_success
  map="$output"
  assert_equal "$(json_of "$(array_at "$map" '.suites | keys')")" '["unit"]'
  @get runner "$map" '.suites.unit.runner'
  assert_equal "$runner" ttt
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests | keys')")" '["spec/a.spec","spec/b.spec"]'
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests["spec/a.spec"].reads')")" '["lib/a.sh","spec/a.spec"]'
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests["spec/b.spec"].reads')")" '["lib/b.sh","spec/b.spec"]'
  @get tests_status "$map" '.suites.unit.tests["spec/a.spec"].status'
  assert_equal "$tests_status" passed
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests["spec/a.spec"].execs')")" '["cat","head","sed","sh"]'
  @get commit "$map" '.commit'
  assert_equal "$commit" null
  @get tests_commit "$map" '.suites.unit.tests["spec/a.spec"].commit'
  assert_equal "$tests_commit" null
  grep -q "suite 'crate' is not keyed by file path" <<< "$stderr"
  grep -q "0 entry(ies) carried forward, 2 file(s) to trace" <<< "$stderr"
}

@test "map: each entry names the commit the run records" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  head="$(commit_proj head)"
  cd "$TEST_PROJ"

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" "" "$RUN_ONE"
  assert_success
  @get commit "$output" '.commit'
  assert_equal "$commit" "$head"
  @get tests_commit "$output" '.suites.unit.tests["spec/a.spec"].commit'
  assert_equal "$tests_commit" "$head"
}

@test "map: the harness's own reads, its config among them, are not the test's" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf '/dev/null\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'harness\n' > "$TEST_PROJ/lib/loaded.sh"
  printf '{}\n' > "$TEST_PROJ/manifest.json"
  printf '{}\n' > "$TEST_PROJ/testmap.json"
  track_files lib spec manifest.json testmap.json
  cd "$TEST_PROJ"
  # A harness that sources a tracked file itself, and reads its config in
  # children, as `ops test suite` does, before handing the spec on.
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
. ./lib/loaded.sh
config="$(cat testmap.json manifest.json)"
[ -f manifest.json ] && cat testmap.json >/dev/null
sh "$RUNNER" "$2"
exit $?
SH

  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" "" "$RUN_ONE"
  assert_success
  assert_equal "$(json_of "$(array_at "$output" '.suites.unit.tests["spec/a.spec"].reads')")" '["spec/a.spec"]'
}

@test "map: refuses to run with no command to run a test file with" {
  run testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" ""
  assert_failure
  assert_output --partial "no command to run a test file with"
}

@test "map: a test that fails still records what it read, with its status" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'lib/a.sh\n1\n' > "$TEST_PROJ/spec/a.spec"
  track_files lib spec
  cd "$TEST_PROJ"

  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" "" "$RUN_ONE"
  assert_success
  @get tests_status "$output" '.suites.unit.tests["spec/a.spec"].status'
  assert_equal "$tests_status" failed
  assert_equal "$(json_of "$(array_at "$output" '.suites.unit.tests["spec/a.spec"].reads')")" '["lib/a.sh","spec/a.spec"]'
}

@test "map: starts from a prior map, carrying an entry whose files are unchanged since its commit, tracing one whose file changed, and dropping one for a file the suite no longer has" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'y\n' > "$TEST_PROJ/lib/b.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'lib/b.sh\n0\n' > "$TEST_PROJ/spec/b.spec"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/gone.spec"
  first="$(commit_proj first)"
  printf 'yy\n' > "$TEST_PROJ/lib/b.sh"
  rm "$TEST_PROJ/spec/gone.spec"
  second="$(commit_proj second)"
  prior="$(map_with "\"$first\"" \
    "spec/a.spec=$(entry_at "\"$first\"" lib/a.sh spec/a.spec)" \
    "spec/b.spec=$(entry_at "\"$first\"" lib/b.sh spec/b.spec)" \
    "spec/gone.spec=$(entry_at "\"$first\"" lib/a.sh spec/gone.spec)"
  )"
  cd "$TEST_PROJ"

  CI_COMMIT_SHA="$second" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$prior" "" "$RUN_ONE"
  assert_success
  map="$output"
  @get commit "$map" '.commit'
  assert_equal "$commit" "$second"
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests | keys')")" '["spec/a.spec","spec/b.spec"]'
  @get tests_commit "$map" '.suites.unit.tests["spec/a.spec"].commit'
  assert_equal "$tests_commit" "$first"
  @get unit_tests_commit "$map" '.suites.unit.tests["spec/b.spec"].commit'
  assert_equal "$unit_tests_commit" "$second"
  assert_equal "$(json_of "$(array_at "$map" '.suites.unit.tests["spec/b.spec"].reads')")" '["lib/b.sh","spec/b.spec"]'
  grep -q "1 entry(ies) carried forward, 1 file(s) to trace" <<< "$stderr"
  grep -q "tracing spec/b.spec" <<< "$stderr"
  [[ "$stderr" != *"tracing spec/a.spec"* ]]
}

@test "map: a prior entry traced at a commit this clone does not hold, or at none, is traced again" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'y\n' > "$TEST_PROJ/lib/b.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'lib/b.sh\n0\n' > "$TEST_PROJ/spec/b.spec"
  head="$(commit_proj head)"
  prior="$(map_with "\"$head\"" \
    "spec/a.spec=$(entry_at '"deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"' lib/a.sh spec/a.spec)" \
    "spec/b.spec=$(entry_at null lib/b.sh spec/b.spec)"
  )"
  cd "$TEST_PROJ"

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$prior" "" "$RUN_ONE"
  assert_success
  @get commit "$output" '.suites.unit.tests["spec/a.spec"].commit'
  assert_equal "$commit" "$head"
  @get tests_commit "$output" '.suites.unit.tests["spec/b.spec"].commit'
  assert_equal "$tests_commit" "$head"
  grep -q "the commit deadbeef is not in this clone" <<< "$stderr"
  grep -q "0 entry(ies) carried forward, 2 file(s) to trace" <<< "$stderr"
}

@test "map: a run that records no commit carries nothing forward" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  head="$(commit_proj head)"
  prior="$(map_with "\"$head\"" "spec/a.spec=$(entry_at "\"$head\"" lib/a.sh spec/a.spec)")"
  cd "$TEST_PROJ"

  unset CI_COMMIT_SHA
  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$prior" "" "$RUN_ONE"
  assert_success
  @get commit "$output" '.suites.unit.tests["spec/a.spec"].commit'
  assert_equal "$commit" null
  grep -q "0 entry(ies) carried forward, 1 file(s) to trace" <<< "$stderr"
}

@test "map: keeps the map after every file, and a run whose test ends by a signal stops there with what it has" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  for spec in a b c; do
    printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/$spec.spec"
  done
  head="$(commit_proj head)"
  cd "$TEST_PROJ"
  # The run of b.spec is cut short by a signal, as a timeout cuts a job.
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
[ "$2" != spec/b.spec ] || kill -TERM $$
sh "$RUNNER" "$2"
exit $?
SH

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" "" "$RUN_ONE"
  assert_failure
  grep -q "the run of spec/b.spec ended by signal 15; not recorded" <<< "$stderr"
  [[ "$stderr" != *"tracing spec/c.spec"* ]]

  kept="$(testing__trace__latest_map)"
  @get commit "$kept" '.commit'
  assert_equal "$commit" "$head"
  assert_equal "$(json_of "$(array_at "$kept" '.suites.unit.tests | keys')")" '["spec/a.spec"]'
  assert_equal "$(keys_at "$(git -C "$TEST_PROJ" notes --ref testing-trace show "$head")" .suites.unit.tests)" '["spec/a.spec"]'
}

@test "map: refuses a budget that is not a whole number of seconds" {
  run testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" 2h "$RUN_ONE"
  assert_failure
  assert_output --partial "the budget is a whole number of seconds, not '2h'"
}

@test "map: a budget of zero seconds traces no file, and says how many are left" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/b.spec"
  track_files lib spec
  cd "$TEST_PROJ"

  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" 0 "$RUN_ONE"
  assert_success
  assert_equal "$(json_of "$(array_at "$output" '.suites.unit.tests | keys')")" '[]'
  grep -q "the budget is spent; 2 of 2 file(s) are left for the next run" <<< "$stderr"
  [[ "$stderr" != *"tracing spec/a.spec"* ]]
}

@test "map: stops between two files once the budget is spent, keeping what it traced for the next run" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  for spec in a b c; do
    printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/$spec.spec"
  done
  head="$(commit_proj head)"
  cd "$TEST_PROJ"
  # Each file's run takes five seconds, so a budget of three seconds is spent
  # once the first file is traced.
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
sleep 5
sh "$RUNNER" "$2"
exit $?
SH

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "" 3 "$RUN_ONE"
  assert_success
  assert_equal "$(json_of "$(array_at "$output" '.suites.unit.tests | keys')")" '["spec/a.spec"]'
  grep -q "the budget is spent; 2 of 3 file(s) are left for the next run" <<< "$stderr"
  [[ "$stderr" != *"tracing spec/b.spec"* ]]

  kept="$(testing__trace__latest_map)"
  assert_equal "$(json_of "$(array_at "$kept" '.suites.unit.tests | keys')")" '["spec/a.spec"]'
  assert_equal "$(keys_at "$(git -C "$TEST_PROJ" notes --ref testing-trace show "$head")" .suites.unit.tests)" '["spec/a.spec"]'
}
