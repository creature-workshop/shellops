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
  @obj strata '.commit' abc123
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  @get commit "$output" '.strata.commit'
  assert_equal "$commit" "abc123"
  run self__lock__seed doc "$OWNER"
  assert_output "42"
}

@test "self__dependencies__imports: a lock written before the imports map existed reads its run-time git entries without their scope, and its first set_imports drops the git map" {
  @obj git_strata '.commit' abc123 '.scope' run-time
  @obj git_tool '.commit' def456 '.scope' dev-time '.repository' ../tool.git
  @obj first \
    '.strata' "$git_strata" \
    '.tool' "$git_tool"
  @obj second '.git' "$first"
  self__lock__set_section dependencies "$second" "$OWNER"

  run self__dependencies__imports "$OWNER"
  assert_success
  @get commit "$output" '.strata.commit'
  assert_equal "$commit" "abc123"
  @get scope "$output" '.strata.scope' none
  assert_equal "$scope" "none"
  @get tool "$output" '.tool' none
  assert_equal "$tool" "none"

  @obj strata '.commit' abc123
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$OWNER"
  run self__lock__get_section dependencies "$OWNER"
  @get git "$output" '.git' none
  assert_equal "$git" "none"
  @get strata_commit "$output" '.imports.strata.commit'
  assert_equal "$strata_commit" "abc123"
}

@test "self__dependencies__set_tools: writes the tools under dependencies, the git channel among them, keeping the seeds and the imports" {
  self__lock__set_seeds 42 43 "$OWNER"
  @obj strata '.commit' abc123
  @obj first '.strata' "$strata"
  self__dependencies__set_imports "$first" "$OWNER"
  self__dependencies__set_tools "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")" "$OWNER"

  run self__lock__seed doc "$OWNER"
  assert_output "42"
  run self__lock__read "$OWNER"
  @get version "$output" '.dependencies.tools.system.jq.version'
  assert_equal "$version" "1.6"
  @get shell_version "$output" '.dependencies.tools.git."shell-scan".version'
  assert_equal "$shell_version" "da3ddd31b8dd705898931470d675ca4c35aaf730"
  @get commit "$output" '.dependencies.imports.strata.commit'
  assert_equal "$commit" "abc123"
}

@test "self__dependencies__tools_of_registry: the registry by channel, the git channel kept with the parent a tree is reached through, without the channel and the origin of each entry" {
  run self__dependencies__tools_of_registry "$(cat "$SHELLOPS_DIR/lib/self/dependencies/registry.fixture.json")"
  assert_success
  [ "$(sorted_json_of "$output")" = "$(sorted_json_of "$(cat "$SHELLOPS_DIR/lib/self/dependencies/tools.fixture.json")")" ]
}
