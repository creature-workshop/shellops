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
  assert_struct "{}"

  self__lock__set_seeds 42 43 "$OWNER"
  @obj at1 '.commit' abc123
  @obj at2 '.strata' "$at1"
  self__dependencies__set_imports "$at2" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  @get at3 "$output" '.strata.commit'
  assert_equal "$at3" "abc123"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
}

@test "self__dependencies__imports: a lock written before the imports map existed reads its run-time git entries without their scope, and its first set_imports drops the git map" {
  @obj at4 '.commit' abc123 '.scope' run-time
  @obj at5 '.commit' def456 '.scope' dev-time '.repository' ../tool.git
  @obj at6 \
    '.strata' "$at4" \
    '.tool' "$at5"
  @obj at7 '.git' "$at6"
  self__lock__set_section dependencies "$at7" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  @get at8 "$output" '.strata.commit'
  assert_equal "$at8" "abc123"
  @get at9 "$output" '.strata.scope' none
  assert_equal "$at9" "none"
  @get at10 "$output" '.tool' none
  assert_equal "$at10" "none"

  @obj at11 '.commit' abc123
  @obj at12 '.strata' "$at11"
  self__dependencies__set_imports "$at12" "$OWNER"
  run self__lock__get_section dependencies "$OWNER"
  @get at13 "$output" '.git' none
  assert_equal "$at13" "none"
  @get at14 "$output" '.imports.strata.commit'
  assert_equal "$at14" "abc123"
}

@test "self__dependencies__set_tools: writes the tools under dependencies, the git channel among them, keeping the seeds and the imports" {
  self__lock__set_seeds 42 43 "$OWNER"
  @obj at15 '.commit' abc123
  @obj at16 '.strata' "$at15"
  self__dependencies__set_imports "$at16" "$OWNER"
  self__dependencies__set_tools "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" "$OWNER"

  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__read "$OWNER"
  @get at17 "$output" '.dependencies.tools.system.jq.version'
  assert_equal "$at17" "1.6"
  @get at18 "$output" '.dependencies.tools.git."shell-scan".version'
  assert_equal "$at18" "da3ddd31b8dd705898931470d675ca4c35aaf730"
  @get at19 "$output" '.dependencies.imports.strata.commit'
  assert_equal "$at19" "abc123"
}

@test "self__dependencies__tools_of_registry: the registry by channel, the git channel kept with the parent a tree is reached through, without the channel and the origin of each entry" {
  run self__dependencies__tools_of_registry "$(cat "$SHELLOPS_DIR/lib/self/dependencies/registry.fixture.json")"
  assert_success
  [ "$(sorted_json_of "$output")" = "$(sorted_json_of "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")")" ]
}
