#!/usr/bin/env bats
# lib/self/lock: the lock's path and presence; the empty lock when a
# repository has none; a write in the fixed shape, seeds first, that a plain
# shell read of one line answers; the release record beside the seeds; a
# write that keeps what it does not set;
# and the tools map a resolver's registry becomes.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/lock/api.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__lock__path: the lock under the root given, and under PROJ when none" {
  run self__lock__path "$OWNER"
  assert_success
  assert_output "$OWNER/.ops/lock"

  PROJ="$OWNER" run self__lock__path
  assert_success
  assert_output "$OWNER/.ops/lock"
}

@test "self__lock__present: false before a write, true after" {
  run self__lock__present "$OWNER"
  assert_output "false"

  self__lock__set_seeds 42 43 "$OWNER"
  run self__lock__present "$OWNER"
  assert_output "true"
}

@test "self__lock__read: the empty lock when the repository has none" {
  run self__lock__read "$OWNER"
  assert_success
  assert_equal "$(@get "$output" '.dependencies')" "{}"
  assert_equal "$(@get "$output" '.features')" "{}"
  assert_equal "$(@get "$output" '.seeds' 'none')" "none"
}

@test "self__lock__write: the fixed shape, the seeds first under their own key, one member per line" {
  self__lock__set_seeds 42 43 "$OWNER"
  run cat "$OWNER/.ops/lock"
  assert_success
  assert_line --index 0 "{"
  assert_line --index 1 '  "seeds": {'
  assert_line --index 2 '    "doc": 42,'
  assert_line --index 3 '    "line": 43'
  assert_line --index 4 '  },'
  assert_line --index 5 '  "dependencies": {},'
  assert_line --index 6 '  "features": {}'
  assert_line --index 7 "}"
}

@test "self__lock__record and self__lock__set_record: each field of the release record reads back from the lock, under release after the seeds, and nothing reads from no lock" {
  run self__lock__record latest "$OWNER"
  assert_success
  assert_output ""

  self__lock__set_seeds 42 43 "$OWNER"
  self__lock__set_record latest 1.2.0-dev.3 "$OWNER"
  self__lock__set_record stable 1.1.0 "$OWNER"

  assert_equal "$(self__lock__record latest "$OWNER")" "1.2.0-dev.3"
  assert_equal "$(self__lock__record stable "$OWNER")" "1.1.0"
  assert_equal "$(self__lock__seed doc "$OWNER")" "42"

  run cat "$OWNER/.ops/lock"
  assert_line --index 4 '  },'
  assert_line --index 5 '  "release": {'
  assert_line --index 6 '    "latest": "1.2.0-dev.3",'
  assert_line --index 7 '    "stable": "1.1.0"'
  assert_line --index 8 '  },'
  assert_line --index 9 '  "dependencies": {},'
}

@test "self__lock__seed: each seed reads back from the lock's own line, and nothing reads from no lock" {
  run self__lock__seed doc "$OWNER"
  assert_success
  assert_output ""

  self__lock__set_seeds 42 43 "$OWNER"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__seed line "$OWNER"
  assert_output "43"
}

@test "self__lock__set_tools: keeps the seeds and writes the tools under dependencies" {
  self__lock__set_seeds 42 43 "$OWNER"
  self__lock__set_tools "$(cat "$SHELLOPS_DIR/lib/self/lock/tools.fixture.json")" "$OWNER"

  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__read "$OWNER"
  assert_equal "$(@get "$output" '.dependencies.tools.system.jq.version')" "1.6"
  assert_equal "$(@get "$output" '.features')" "{}"
}

@test "self__lock__set_seeds: keeps the tools the lock already holds" {
  self__lock__set_tools "$(cat "$SHELLOPS_DIR/lib/self/lock/tools.fixture.json")" "$OWNER"
  self__lock__set_seeds 7 8 "$OWNER"

  run self__lock__read "$OWNER"
  assert_equal "$(@get "$output" '.seeds.doc')" "7"
  assert_equal "$(@get "$output" '.dependencies.tools.system.shellcheck.version')" "0.9.0"
}

@test "self__lock__write: a lock that already reads so is left untouched" {
  self__lock__set_seeds 42 43 "$OWNER"
  touch -d '2000-01-01' "$OWNER/.ops/lock"
  self__lock__set_seeds 42 43 "$OWNER"
  [ "$(date -r "$OWNER/.ops/lock" +%Y)" = "2000" ]
}

@test "self__lock__tools_of_registry: the registry by channel, without the channel and the origin of each entry" {
  run self__lock__tools_of_registry "$(cat "$SHELLOPS_DIR/lib/self/lock/registry.fixture.json")"
  assert_success
  [ "$(printf '%s' "$output" | jq -S .)" = "$(jq -S . "$SHELLOPS_DIR/lib/self/lock/tools.fixture.json")" ]
}

@test "self__lock__section and self__lock__set_section: a resolver's section reads back from the lock, after the four named keys and in alphabetical order with the other sections, and the empty map reads from no lock" {
  run self__lock__section intake "$OWNER"
  assert_success
  assert_output "{}"

  self__lock__set_record latest 1.2.3 "$OWNER"
  self__lock__set_section intake "$(@obj '.["docs@example.com"]' "$(@obj '.id' in-1 '.address' abc@intake.linear.app)")" "$OWNER"
  self__lock__set_section alpha "$(@obj '.first' true)" "$OWNER"
  run self__lock__section intake "$OWNER"
  assert_success
  assert_equal "$(@get "$output" '.["docs@example.com"].id')" "in-1"
  assert_equal "$(@get "$output" '.["docs@example.com"].address')" "abc@intake.linear.app"

  run cat "$OWNER/.ops/lock"
  assert_line --index 1 '  "release": {'
  assert_line --index 4 '  "dependencies": {},'
  assert_line --index 5 '  "features": {},'
  assert_line --index 6 '  "alpha": {'
  assert_line --index 9 '  "intake": {'

  run self__lock__record latest "$OWNER"
  assert_output "1.2.3"
}
