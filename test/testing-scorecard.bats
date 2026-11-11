#!/usr/bin/env bats
# Every project helper and a few cases set $PROJ inside a bats subshell:
# shellcheck disable=SC2030,SC2031

# Most cases are golden-file fixtures under test/fixtures/scorecard/: a
# <name>.manifest.json, a <name>.files listing the tree to materialize, an
# optional <name>.tree/ holding the files whose contents matter (the ones the
# import scanner reads), and a <name>.scorecard.json holding the expected
# report. The first test iterates every golden and diffs the live output
# against it, so a new case is three data files, no new test code. The
# remaining tests cover what a full-output diff can't: a config that must
# fail, the text renderer, and the CLI.

FIXTURES="$BATS_TEST_DIRNAME/fixtures/scorecard"

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard/api.sh"
  import "$SHELLOPS_DIR/lib/testing/scorecard/gate.sh"

  # The goldens describe a repo that has recorded no run, so the surrounding
  # shell must not point the report at a metrics directory that has.
  unset TESTING_METRICS_DIR

  @is_true "$(testing__adapter_registered shellspec)" || testing__register_adapter shellspec
  @is_true "$(testing__adapter_registered gotest)" || testing__register_adapter gotest
}

teardown() {
  rm -rf "${TEST_PROJ:-}"
  return 0
}

# Stub runners standing in for real frameworks: enough contract for
# registration, plus the suite-config fragment the scorecard's suites validation
# composes. Two of them so the polyglot fixtures exercise multi-runner
# composition. Empty defaults so the fixtures' explicit root/glob pass through.
__stub_suite_schema() {
  printf '%s' '{
    "type": "object",
    "required": ["runner"],
    "properties": {
      "runner": { "const": "'"$1"'" },
      "root": { "type": "string" },
      "glob": { "type": "string" },
      "exclude": { "type": ["string", "array"] },
      "discovery": { "type": "array", "items": { "type": "string" } }
    },
    "additionalProperties": false
  }'
}

shellspec_run_selected() { :; }
shellspec_run_all() { :; }
shellspec_suite_defaults() { echo '{}'; }
shellspec_suite_schema() { __stub_suite_schema shellspec; }

gotest_run_selected() { :; }
gotest_run_all() { :; }
gotest_suite_defaults() { echo '{}'; }
gotest_suite_schema() { __stub_suite_schema gotest; }

# Materializes a fixture into a throwaway $PROJ: the file tree from <name>.files,
# the contents of <name>.tree/ over it when there is one, then its manifest.
load_fixture() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"

  while IFS= read -r path; do
    [ -n "$path" ] || continue
    mkdir -p "$TEST_PROJ/$(dirname "$path")"
    touch "$TEST_PROJ/$path"
  done < "$FIXTURES/$name.files"

  if [ -d "$FIXTURES/$name.tree" ]; then
    cp -R "$FIXTURES/$name.tree/." "$TEST_PROJ/"
  fi

  cp "$FIXTURES/$name.manifest.json" "$TEST_PROJ/manifest.json"
}

# Self-contained throwaway projects for the inline (no-fixture) CLI cases. All
# $PROJ/$TEST_PROJ handling stays inside these helpers so shellcheck does not
# flag the exports/uses as subshell-local (SC2030/SC2031); the @tests only call
# a helper, then run cli/test. Same convention as load_fixture.
make_incomplete_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/stray.sh"
  echo '{ "testing": { "areas": { "lib": { "source": "lib" } } } }' > "$TEST_PROJ/manifest.json"
}

make_unconfigured_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  echo '{}' > "$TEST_PROJ/manifest.json"
}

# A lib grouper with one declared child and one directory nothing declares,
# spelled for the bats runner so cli/test can score it: the mapping is total,
# and lib/beta is the advisory finding.
make_undeclared_dir_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib/alpha" "$TEST_PROJ/lib/beta" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/alpha/a.sh" "$TEST_PROJ/lib/beta/b.sh" "$TEST_PROJ/test/lib.bats" "$TEST_PROJ/test/alpha.bats"
  echo '{ "testing": { "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } }, "areas": { "lib": { "source": "lib", "full_suite": true, "tests": { "unit": ["test/lib.bats"] }, "areas": { "alpha": { "source": "lib/alpha", "full_suite": false, "tests": { "unit": ["test/alpha.bats"] } } } }, "manifest": { "source": "manifest.json", "tests": {} } } } }' > "$TEST_PROJ/manifest.json"
}

# A complete mapping with a test file listed under an area: lib/covered.sh is the
# source, test/covered.bats its declared unit test under the suite root.
make_tests_listed_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/test/covered.bats"
  echo '{ "testing": { "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } }, "areas": { "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] } } } } }' > "$TEST_PROJ/manifest.json"
}

# A git work tree where the index and the disk disagree: parser declares an
# entry whose file exists but was never added, and a second spec under the
# root is likewise on disk only.
make_untracked_specs_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  git -C "$TEST_PROJ" init -q
  mkdir -p "$TEST_PROJ/src/parser" "$TEST_PROJ/spec"
  touch "$TEST_PROJ/src/parser/parse.sh"
  touch "$TEST_PROJ/spec/parser_spec.sh"
  touch "$TEST_PROJ/spec/untracked_spec.sh"  # declared in the manifest, never added
  touch "$TEST_PROJ/spec/scratch_spec.sh"    # under the root, never added
  echo '{ "testing": { "suites": { "unit": { "runner": "shellspec", "root": "spec", "glob": "*_spec.sh" } }, "areas": { "parser": { "source": "src/parser", "tests": { "unit": ["spec/parser_spec.sh", "spec/untracked_spec.sh"] } } } } }' > "$TEST_PROJ/manifest.json"
  git -C "$TEST_PROJ" add src spec/parser_spec.sh manifest.json
}

@test "scorecard matches each golden fixture" {
  failed=""
  for golden in "$FIXTURES"/*.scorecard.json; do
    name="$(basename "$golden" .scorecard.json)"
    load_fixture

    actual="$(testing__scorecard__scorecard)"
    if ! diff <(sorted_json_of "$(cat "$golden")") <(sorted_json_of "$actual") >/dev/null; then
      echo "## scorecard mismatch for fixture: $name"
      diff <(sorted_json_of "$(cat "$golden")") <(sorted_json_of "$actual") || true
      failed="$failed $name"
    fi
    rm -rf "$TEST_PROJ"
  done
  [ -z "$failed" ] || { echo "mismatched fixtures:$failed"; false; }
}

# The golden fixtures run in mktemp dirs (not git work trees), so they exercise
# the find fallback. In a real repo the scorecard reads `git ls-files`, which
# sees only tracked files -- an untracked scratch file must not read as
# unmapped. This is the only test that hits the git branch of tracked_files.
@test "in a git work tree, only tracked files are scored" {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  git -C "$TEST_PROJ" init -q
  mkdir -p "$TEST_PROJ/src/parser"
  touch "$TEST_PROJ/src/parser/parse.sh"
  cp "$FIXTURES/cli-smoke.manifest.json" "$TEST_PROJ/manifest.json"
  touch "$TEST_PROJ/extra.txt"     # tracked, covered by no area -> unmapped
  touch "$TEST_PROJ/scratch.tmp"   # untracked -> must not be scored at all
  git -C "$TEST_PROJ" add src/parser/parse.sh manifest.json extra.txt

  run testing__scorecard__scorecard
  [ "$status" -eq 0 ]
  # The tracked, unmapped file IS reported -> git ls-files saw the tracked
  # set (so the exclusion below isn't passing on an empty list).
  @println "$(json_at "$output" .gaps.unmapped.files)" | grep -qxF -- "extra.txt"
  # The untracked file is omitted by git ls-files -> never reported.
  # shellcheck disable=SC2143  # bats does not fail a test on a negated pipeline
  [ -z "$(@println "$(json_at "$output" .gaps.unmapped.files)" | grep -xF -- "scratch.tmp")" ]
}

# The dead-entry and orphan checks read the same tracked set discovery reads:
# an explicit entry naming an untracked file is dead even though the file is on
# disk, and an untracked file under the suite root is not an orphan -- a file
# git does not track is not a test anywhere in the system.
@test "in a git work tree, entries and orphans are judged against the index" {
  make_untracked_specs_proj

  run testing__scorecard__scorecard
  [ "$status" -eq 0 ]
  [ "$(text_at "$output" '.gaps.dead_tests[0].entry')" = "spec/untracked_spec.sh" ]
  [ "$(text_at "$output" .gaps.orphans)" = "{}" ]
}

@test "an invalid suites config fails" {
  name=invalid-suites
  load_fixture

  run testing__scorecard__scorecard
  [ "$status" -ne 0 ]
}

@test "render reports gaps and the verdict" {
  name=gappy
  load_fixture
  scorecard="$(testing__scorecard__scorecard)"

  run testing__scorecard__render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"unmapped files"* ]]
  [[ "$output" == *"orphan tests (unit"* ]]
  [[ "$output" == *"ready: no"* ]]
}

@test "render shows the tests an area's importers brought" {
  name=importers
  load_fixture
  scorecard="$(testing__scorecard__scorecard)"

  run testing__scorecard__render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"lexer  tests: unit=2 (1 from importers)"* ]]
  [[ "$output" == *"core  tests: none [full_suite]"* ]]
  [[ "$output" == *"ready: yes"* ]]
}

@test "render reports ready on a total mapping" {
  name=ready
  load_fixture
  scorecard="$(testing__scorecard__scorecard)"

  run testing__scorecard__render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ready: yes"* ]]
}

@test "cli/test scorecard --json emits the report" {
  name=cli-smoke
  load_fixture

  run "$SHELLOPS_DIR/cli/test" scorecard --json
  [ "$status" -eq 0 ]
  [ "$(text_at "$output" .configured)" = "true" ]
}

@test "cli/test rejects an unknown verb" {
  run "$SHELLOPS_DIR/cli/test" frobnicate
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown verb"* ]]
}

@test "cli/test scorecard --check passes on a total mapping" {
  name=cli-smoke
  load_fixture

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -eq 0 ]
  [[ "$output" == *"ready: yes"* ]]
}

@test "cli/test scorecard --check fails on an incomplete mapping" {
  make_incomplete_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -ne 0 ]
  [[ "$output" == *"ready: no"* ]]
}

@test "cli/test scorecard --check passes when there is no testing config" {
  make_unconfigured_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -eq 0 ]
}

# Regression guard for OPS-298: a test file lives under the suite root, so the
# orphan check owns it -- the source-only unmapped predicate used to report it as
# unmapped, disagreeing with the resolver, which maps it via the area's tests.
@test "a file listed in an area's tests is not reported as unmapped" {
  make_tests_listed_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --json
  [ "$status" -eq 0 ]
  # shellcheck disable=SC2143  # bats does not fail a test on a negated pipeline
  [ -z "$(@println "$(json_at "$output" .gaps.unmapped.files)" | grep -xF -- "test/covered.bats")" ]
}

# A mapping with every path covered, one area tested and one area that is code
# with no test and no inert declaration.
make_untested_area_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/builtins" "$TEST_PROJ/docs" "$TEST_PROJ/spec"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/builtins/int.op.sh" "$TEST_PROJ/docs/a.md" "$TEST_PROJ/spec/covered_spec.sh"
  echo '{ "testing": { "suites": { "unit": { "runner": "shellspec", "root": "spec", "glob": "*_spec.sh" } }, "areas": { "lib": { "source": "lib", "tests": { "unit": ["spec/covered_spec.sh"] } }, "builtins": { "source": "builtins" }, "docs": { "source": "docs", "tests": {} }, "manifest": { "source": "manifest.json", "tests": {} } } } }' > "$TEST_PROJ/manifest.json"
}

@test "an untested code area is reported as a gap and tagged, an inert one is tagged inert, and the verdict counts it" {
  make_untested_area_proj
  scorecard="$(testing__scorecard__scorecard)"

  assert_equal "$(json_at "$scorecard" .gaps.untested_areas)" '["builtins"]'
  assert_equal "$(json_at "$scorecard" .summary.untested_areas)" '1'
  assert_equal "$(json_at "$scorecard" .summary.ready)" 'false'
  assert_equal "$(picked_each "$(json_at "$scorecard" .areas)" name inert)" '[{"name":"lib","inert":false},{"name":"builtins","inert":false},{"name":"docs","inert":true},{"name":"manifest","inert":true}]'

  run testing__scorecard__render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  builtins  tests: none [untested]"* ]]
  [[ "$output" == *"  docs  tests: none [inert]"* ]]
  [[ "$output" == *"untested areas (1): builtins"* ]]
  [[ "$output" == *"ready: no"* ]]
}

@test "an undeclared directory under a grouping area is reported as advisory, a leaf's internal directory is not, and the verdict ignores both" {
  name=grouper-gap
  load_fixture
  scorecard="$(testing__scorecard__scorecard)"

  assert_equal "$(json_at "$scorecard" .gaps.undeclared_dirs)" '[{"area":"lib","path":"lib/beta"},{"area":"lib","path":"lib/gamma"}]'
  assert_equal "$(json_at "$scorecard" .summary.undeclared_dirs)" '2'
  assert_equal "$(json_at "$scorecard" .summary.ready)" 'true'

  run testing__scorecard__render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"undeclared directory (advisory): lib/beta falls to lib"* ]]
  [[ "$output" == *"undeclared directory (advisory): lib/gamma falls to lib"* ]]
  [[ "$output" != *"cli/sub"* ]]
  [[ "$output" == *"ready: yes"* ]]
}

@test "cli/test scorecard --check exits 2 on a complete mapping with an undeclared directory, and names it" {
  make_undeclared_dir_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -eq 2 ]
  [[ "$output" == *"undeclared directory (advisory): lib/beta falls to lib"* ]]
  [[ "$output" == *"ready: yes"* ]]
  [[ "$output" == *"mapping complete, with 1 undeclared directory(ies)"* ]]
}

@test "verdict: a complete mapping is clean, an incomplete one blocked, a complete one with an undeclared directory advisory, and a malformed report blocked" {
  name=ready
  load_fixture
  assert_equal "$(testing__scorecard__verdict "$(testing__scorecard__scorecard)" 2>/dev/null)" "clean"
  rm -rf "$TEST_PROJ"

  make_incomplete_proj
  run testing__scorecard__verdict "$(testing__scorecard__scorecard)"
  assert_output --partial "mapping incomplete"
  assert_equal "$(testing__scorecard__verdict "$(testing__scorecard__scorecard)" 2>/dev/null)" "blocked"
  rm -rf "$TEST_PROJ"

  name=grouper-gap
  load_fixture
  run testing__scorecard__verdict "$(testing__scorecard__scorecard)"
  assert_output --partial "mapping complete, with 2 undeclared directory(ies)"
  assert_equal "$(testing__scorecard__verdict "$(testing__scorecard__scorecard)" 2>/dev/null)" "advisory"

  run testing__scorecard__verdict '{"configured": true}'
  assert_output --partial "malformed"
  assert_equal "$(testing__scorecard__verdict '{"configured": true}' 2>/dev/null)" "blocked"
}

@test "exit_status: clean is 0, blocked is 1, advisory is 2" {
  assert_equal "$(testing__scorecard__exit_status clean)" "0"
  assert_equal "$(testing__scorecard__exit_status blocked)" "1"
  assert_equal "$(testing__scorecard__exit_status advisory)" "2"
}
