#!/usr/bin/env bats
# lib/self/shellops: the shellops a tree runs on, the submodule its
# .gitmodules vendors as shellops, by any URL, or the tree itself when it
# vendors none; and whether one submodule of a tree is that copy.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/shellops.sh"
  CONSUMER="$BATS_TEST_TMPDIR/consumer"
  mkdir -p "$CONSUMER"
  printf '[submodule "shell/.logs"]\n\tpath = shell/.logs\n\turl = ../shell-logs.git\n[submodule "shell/.ops"]\n\tpath = shell/.ops\n\turl = ../../shellops.git\n' > "$CONSUMER/.gitmodules"
  BARE="$BATS_TEST_TMPDIR/bare"
  mkdir -p "$BARE"
}

@test "self__shellops__is_vendored: the submodule whose entry points at shellops, and no other" {
  run self__shellops__is_vendored "$CONSUMER" shell/.ops
  assert_output true
  run self__shellops__is_vendored "$CONSUMER" shell/.logs
  assert_output false
  run self__shellops__is_vendored "$CONSUMER" vendor/none
  assert_output false
  run self__shellops__is_vendored "$BARE" shell/.ops
  assert_output false
}

@test "self__shellops__of: the vendored copy of a consumer, the tree itself of one that vendors none" {
  run self__shellops__of "$CONSUMER"
  assert_output "$CONSUMER/shell/.ops"
  run self__shellops__of "$BARE"
  assert_output "$BARE"
  run self__shellops__of "$SHELLOPS_DIR"
  assert_output "$SHELLOPS_DIR"
}
