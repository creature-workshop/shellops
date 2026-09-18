#!/usr/bin/env bats

# Where the trace map lives (lib/testing/trace/location.sh): the map
# directory, the file a map is written as, the newest map read back, and
# the schema every map is held to on both sides.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/trace/api.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  export TESTING_TRACE_DIR="$TEST_TMP/trace"
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# A hand-written map at <dir>/<name>, its commit <sha>.
stage_map() {
  mkdir -p "$TESTING_TRACE_DIR"
  printf '{"commit":"%s","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}\n' "$2" \
    > "$TESTING_TRACE_DIR/$1"
}

@test "map_emit: writes a map the schema accepts, named for when and where it was recorded" {
  map='{"commit":"9fa43442abcdef","recorded_at":"2026-09-18T20:00:00Z","tracer":"strace","suites":{}}'
  run testing__trace__map_emit "$map"
  assert_success
  assert_line "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json"
  [ -f "$TESTING_TRACE_DIR/20260918T200000Z-9fa43442.json" ]
}

@test "map_emit: refuses a map the schema rejects, and writes nothing" {
  run testing__trace__map_emit '{"commit":null,"suites":{}}'
  assert_failure
  assert_output --partial "refusing to write a map"
  [ ! -d "$TESTING_TRACE_DIR" ]
}

@test "latest_map: the newest map the directory holds, skipping one that does not read" {
  stage_map 20260901T000000Z-aaaaaaaa.json aaaaaaaa
  stage_map 20260918T000000Z-bbbbbbbb.json bbbbbbbb
  printf 'not a map\n' > "$TESTING_TRACE_DIR/20260919T000000Z-cccccccc.json"

  run testing__trace__latest_map
  assert_success
  assert_equal "$(@get "$(printf '%s\n' "$output" | tail -n 1)" '.commit')" bbbbbbbb
  assert_line --partial "skipping unreadable map"
}

@test "latest_map: nothing when no map has been recorded" {
  run testing__trace__latest_map
  assert_success
  assert_output ""
}

@test "map: the map fixture validates against the map schema" {
  run @validate "$(cat "$SHELLOPS_DIR/lib/testing/trace/map.fixture.json")" "$SHELLOPS_DIR/schema/testing-trace.schema.json"
  assert_success
}
