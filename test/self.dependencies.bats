#!/usr/bin/env bats
# lib/self/dependencies: the git map and the tools map under dependencies
# in the lock, each written keeping what the lock already holds and read
# back; the empty map from no lock; and the tools map a resolver's registry
# becomes.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/dependencies/api.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__dependencies__git and self__dependencies__set_git: the git map reads back from the lock under dependencies, beside the seeds, and the empty map reads from no lock" {
  run self__dependencies__git "$OWNER"
  assert_success
  assert_output "{}"

  self__lock__set_seeds 42 43 "$OWNER"
  self__dependencies__set_git "$(@obj '.strata' "$(@obj '.commit' abc123 '.scope' run-time)")" "$OWNER"

  run self__dependencies__git "$OWNER"
  assert_success
  assert_equal "$(@get "$output" '.strata.commit')" "abc123"
  assert_equal "$(@get "$output" '.strata.scope')" "run-time"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
}

@test "self__dependencies__set_tools: writes the tools under dependencies, keeping the seeds and the git map" {
  self__lock__set_seeds 42 43 "$OWNER"
  self__dependencies__set_git "$(@obj '.strata' "$(@obj '.commit' abc123 '.scope' run-time)")" "$OWNER"
  self__dependencies__set_tools "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" "$OWNER"

  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__read "$OWNER"
  assert_equal "$(@get "$output" '.dependencies.tools.system.jq.version')" "1.6"
  assert_equal "$(@get "$output" '.dependencies.git.strata.commit')" "abc123"
}

@test "self__dependencies__tools_of_registry: the registry by channel, without the channel and the origin of each entry" {
  run self__dependencies__tools_of_registry "$(cat "$SHELLOPS_DIR/lib/self/dependencies/registry.fixture.json")"
  assert_success
  [ "$(printf '%s' "$output" | jq -S .)" = "$(jq -S . "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" ]
}
