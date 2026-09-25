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
  # suite <name> <file>`: it reads the source file the spec names on its
  # first line, through a child so the read is the test's and not the
  # harness's, and exits as the spec's second line says.
  RUN_ONE="$TEST_TMP/run-one"
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
cat "$(head -n 1 "$2")" >/dev/null
exit "$(sed -n 2p "$2")"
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
  __array_at__value="$(@get "$1" "$2")"
  @compact "$__array_at__value"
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
  run --separate-stderr testing__trace__map "$suites" "$RUN_ONE"
  assert_success
  map="$output"
  assert_equal "$(array_at "$map" '.suites | keys')" '["unit"]'
  assert_equal "$(@get "$map" '.suites.unit.runner')" ttt
  assert_equal "$(array_at "$map" '.suites.unit.tests | keys')" '["spec/a.spec","spec/b.spec"]'
  assert_equal "$(array_at "$map" '.suites.unit.tests["spec/a.spec"].reads')" '["lib/a.sh","spec/a.spec"]'
  assert_equal "$(array_at "$map" '.suites.unit.tests["spec/b.spec"].reads')" '["lib/b.sh","spec/b.spec"]'
  assert_equal "$(@get "$map" '.suites.unit.tests["spec/a.spec"].status')" passed
  assert_equal "$(array_at "$map" '.suites.unit.tests["spec/a.spec"].execs')" '["cat","head","sed"]'
  assert_equal "$(@get "$map" '.commit')" null
  assert_equal "$(@get "$map" '.suites.unit.tests["spec/a.spec"].commit')" null
  grep -q "suite 'crate' is not keyed by file path" <<< "$stderr"
  grep -q "2 file(s) to trace" <<< "$stderr"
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

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$RUN_ONE"
  assert_success
  assert_equal "$(@get "$output" '.commit')" "$head"
  assert_equal "$(@get "$output" '.suites.unit.tests["spec/a.spec"].commit')" "$head"
}

@test "map: the harness's own reads are not the test's" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(__testing__trace__permitted)" || skip "ptrace is not permitted here"

  setup_git_proj
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/spec"
  printf 'x\n' > "$TEST_PROJ/lib/a.sh"
  printf 'lib/a.sh\n0\n' > "$TEST_PROJ/spec/a.spec"
  printf 'harness\n' > "$TEST_PROJ/lib/loaded.sh"
  track_files lib spec
  cd "$TEST_PROJ"
  # A harness that sources a tracked file itself before running the test.
  cat > "$RUN_ONE" <<'SH'
#!/bin/sh
. ./lib/loaded.sh
cat "$(head -n 1 "$2")" >/dev/null
SH

  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$RUN_ONE"
  assert_success
  assert_equal "$(array_at "$output" '.suites.unit.tests["spec/a.spec"].reads')" '["lib/a.sh","spec/a.spec"]'
}

@test "map: refuses to run with no command to run a test file with" {
  run testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')"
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

  run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$RUN_ONE"
  assert_success
  assert_equal "$(@get "$output" '.suites.unit.tests["spec/a.spec"].status')" failed
  assert_equal "$(array_at "$output" '.suites.unit.tests["spec/a.spec"].reads')" '["lib/a.sh","spec/a.spec"]'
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
cat "$(head -n 1 "$2")" >/dev/null
SH

  CI_COMMIT_SHA="$head" run --separate-stderr testing__trace__map "$(testing__effective_suites '{"unit":{"runner":"ttt"}}')" "$RUN_ONE"
  assert_failure
  grep -q "the run of spec/b.spec ended by signal 15; not recorded" <<< "$stderr"
  [[ "$stderr" != *"tracing spec/c.spec"* ]]

  kept="$(testing__trace__latest_map)"
  assert_equal "$(@get "$kept" '.commit')" "$head"
  assert_equal "$(array_at "$kept" '.suites.unit.tests | keys')" '["spec/a.spec"]'
  assert_equal "$(git -C "$TEST_PROJ" notes --ref testing-trace show "$head" | jq -c '.suites.unit.tests | keys')" '["spec/a.spec"]'
}
