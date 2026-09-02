#!/usr/bin/env bats

# The action dispatcher: an unknown path names the command, and a forgejo or
# gitlab area points at forge.

setup() {
  load helpers/setup.bash
}

@test "action: unknown forgejo names the forge replacement" {
  run "$SHELLOPS_DIR/action" forgejo sync-labels
  assert_failure
  assert_output --partial "unknown command 'forgejo'"
  assert_output --partial "use 'forge' in place of 'forgejo'"
}

@test "action: unknown gitlab names the forge replacement" {
  run "$SHELLOPS_DIR/action" gitlab sync-labels
  assert_failure
  assert_output --partial "unknown command 'gitlab'"
  assert_output --partial "use 'forge' in place of 'gitlab'"
}

@test "action: an unknown name is not pointed at forge" {
  run "$SHELLOPS_DIR/action" not-a-real-area
  assert_failure
  assert_output --partial "unknown command 'not-a-real-area'"
  refute_output --partial "use 'forge'"
}
