#!/usr/bin/env bats

# The scorecard as a gate. A check that could not answer leaves no gaps behind,
# and a gate that counts those zeros reports a mapping nobody measured. Two
# guards keep that from happening: the report refuses to be built from a check
# that failed, and the gate refuses a report whose blocks never arrived.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard/api.sh"

  # The gate's verdict must come from the mapping, not from a rollout block the
  # surrounding shell happens to point at.
  unset TESTING_METRICS_DIR
}

teardown() {
  rm -rf "${TEST_PROJ:-}"
  return 0
}

# A throwaway project whose mapping is total: lib/covered.sh is the lib area's
# source and test/covered.bats its declared unit test, and a second area owns
# the manifest, so an undisturbed run reports ready.
make_ready_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/test/covered.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": {
    "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] } },
    "config": { "source": "manifest.json", "tests": {} } } } }
JSON
}

# Puts a jq on PATH that exits non-zero for the named filter file and hands
# every other call to the real one, so exactly one check answers nothing.
break_jq_filter() {
  STUBBED_BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBBED_BIN"
  cat > "$STUBBED_BIN/jq" <<'STUB'
#!/bin/sh
for arg in "$@"; do
  case "$arg" in
    */"$BROKEN_JQ_FILTER") exit 3 ;;
  esac
done
exec "$REAL_JQ" "$@"
STUB
  chmod +x "$STUBBED_BIN/jq"

  BROKEN_JQ_FILTER="$1"
  # type -P names the binary: under the silt backend jq is a shell function,
  # and a stub that handed off to that name would run itself.
  REAL_JQ="$(type -P jq)"
  export BROKEN_JQ_FILTER REAL_JQ

  PATH="$STUBBED_BIN:$PATH"
  export PATH
  hash -r
}

@test "a mapping this complete is ready when every check answers" {
  make_ready_proj

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -eq 0 ]
  [[ "$output" == *"ready: yes"* ]]
}

@test "a gap check that cannot answer fails the report" {
  make_ready_proj
  break_jq_filter orphans.jq

  run testing__scorecard__scorecard
  [ "$status" -ne 0 ]
}

@test "cli/test scorecard --check fails when a gap check cannot answer" {
  make_ready_proj
  break_jq_filter orphans.jq

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -ne 0 ]
  [[ "$output" != *"ready: yes"* ]]
}

@test "cli/test scorecard --check fails when the areas pass cannot answer" {
  make_ready_proj
  break_jq_filter area_rows.jq

  run "$SHELLOPS_DIR/cli/test" scorecard --check
  [ "$status" -ne 0 ]
  [[ "$output" != *"ready: yes"* ]]
}

@test "is_well_formed: a full report carries every block the gate reads" {
  run testing__scorecard__is_well_formed \
    '{"configured":true,"areas":[],"gaps":{},"summary":{"ready":true}}'
  assert_output true
}

@test "is_well_formed: an unconfigured report has nothing to carry" {
  run testing__scorecard__is_well_formed '{"configured":false}'
  assert_output true
}

@test "is_well_formed: an areas block that is not an array is rejected" {
  run testing__scorecard__is_well_formed \
    '{"configured":true,"areas":"","gaps":{},"summary":{"ready":true}}'
  assert_output false
}

@test "is_well_formed: a report missing its gaps block is rejected" {
  run testing__scorecard__is_well_formed \
    '{"configured":true,"areas":[],"summary":{"ready":true}}'
  assert_output false
}

@test "is_well_formed: a summary with no ready verdict is rejected" {
  run testing__scorecard__is_well_formed \
    '{"configured":true,"areas":[],"gaps":{},"summary":{}}'
  assert_output false
}

@test "is_well_formed: text that is not a struct is rejected" {
  run testing__scorecard__is_well_formed 'not a report'
  assert_output false
}
