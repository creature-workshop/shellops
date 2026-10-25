#!/usr/bin/env bats
# lib/self/dependencies: the imports map and the tools map under
# dependencies in the lock, each written keeping what the lock already
# holds and read back; the imports of a lock written before the imports
# map existed; the empty map from no lock; and the tools map a resolver's
# registry becomes, the git channel among them.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/dependencies/api.sh"
  OWNER="$BATS_TEST_TMPDIR/owner"
  mkdir -p "$OWNER"
}

@test "self__dependencies__imports and self__dependencies__set_imports: the imports read back from the lock under dependencies, beside the seeds, and the empty map reads from no lock" {
  run self__dependencies__imports "$OWNER"
  assert_success
  assert_output "{}"

  self__lock__set_seeds 42 43 "$OWNER"
  self__dependencies__set_imports "$(@obj '.strata' "$(@obj '.commit' abc123)")" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  assert_equal "$(@get "$output" '.strata.commit')" "abc123"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
}

@test "self__dependencies__imports: a lock written before the imports map existed reads its run-time git entries without their scope, and its first set_imports drops the git map" {
  self__lock__set_section dependencies "$(@obj '.git' "$(@obj \
    '.strata' "$(@obj '.commit' abc123 '.scope' run-time)" \
    '.tool' "$(@obj '.commit' def456 '.scope' dev-time '.repository' ../tool.git)"
  )")" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  assert_equal "$(@get "$output" '.strata.commit')" "abc123"
  assert_equal "$(@get "$output" '.strata.scope' none)" "none"
  assert_equal "$(@get "$output" '.tool' none)" "none"

  self__dependencies__set_imports "$(@obj '.strata' "$(@obj '.commit' abc123)")" "$OWNER"
  run self__lock__get_section dependencies "$OWNER"
  assert_equal "$(@get "$output" '.git' none)" "none"
  assert_equal "$(@get "$output" '.imports.strata.commit')" "abc123"
}

@test "self__dependencies__set_tools: writes the tools under dependencies, the git channel among them, keeping the seeds and the imports" {
  self__lock__set_seeds 42 43 "$OWNER"
  self__dependencies__set_imports "$(@obj '.strata' "$(@obj '.commit' abc123)")" "$OWNER"
  self__dependencies__set_tools "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" "$OWNER"

  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__read "$OWNER"
  assert_equal "$(@get "$output" '.dependencies.tools.system.jq.version')" "1.6"
  assert_equal "$(@get "$output" '.dependencies.tools.git."shell-scan".version')" "da3ddd31b8dd705898931470d675ca4c35aaf730"
  assert_equal "$(@get "$output" '.dependencies.imports.strata.commit')" "abc123"
}

@test "self__dependencies__tools_of_registry: the registry by channel, the git channel kept, without the channel and the origin of each entry" {
  run self__dependencies__tools_of_registry "$(cat "$SHELLOPS_DIR/lib/self/dependencies/registry.fixture.json")"
  assert_success
  [ "$(printf '%s' "$output" | jq -S .)" = "$(jq -S . "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" ]
}
