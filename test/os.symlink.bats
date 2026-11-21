#!/usr/bin/env bats
# lib/os/symlink: os__symlink__ensure makes a path a symbolic link to a
# target, repoints a link that has another target and fails on anything
# that is not a link; os__symlink__remove removes the link only while it
# has the given target; os__symlink__present prints whether a path is a
# link to a target.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/os/symlink.sh"

  TARGET="$BATS_TEST_TMPDIR/checkout/tool"
  OTHER="$BATS_TEST_TMPDIR/other-checkout/tool"
  LINK="$BATS_TEST_TMPDIR/bin/tool"
}

@test "os__symlink__present: prints true for a link to the target" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -s "$TARGET" "$LINK"

  run os__symlink__present "$TARGET" "$LINK"
  assert_success
  assert_output true
}

@test "os__symlink__present: prints false for a link to another target" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  ln -s "$OTHER" "$LINK"

  run os__symlink__present "$TARGET" "$LINK"
  assert_success
  assert_output false
}

@test "os__symlink__present: prints false for a regular file and for a path that holds nothing" {
  run os__symlink__present "$TARGET" "$LINK"
  assert_success
  assert_output false

  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf 'mine\n' > "$LINK"

  run os__symlink__present "$TARGET" "$LINK"
  assert_success
  assert_output false
}

@test "os__symlink__ensure: creates the directory that holds the path and links the target" {
  run os__symlink__ensure "$TARGET" "$LINK"
  assert_success
  assert_output "linked $LINK -> $TARGET"

  assert_equal "$(readlink "$LINK")" "$TARGET"
}

@test "os__symlink__ensure: says nothing and changes nothing when the link already has the target" {
  os__symlink__ensure "$TARGET" "$LINK"

  run os__symlink__ensure "$TARGET" "$LINK"
  assert_success
  assert_output ""

  assert_equal "$(readlink "$LINK")" "$TARGET"
}

@test "os__symlink__ensure: repoints a link that has another target" {
  os__symlink__ensure "$OTHER" "$LINK"

  run os__symlink__ensure "$TARGET" "$LINK"
  assert_success

  assert_equal "$(readlink "$LINK")" "$TARGET"
}

@test "os__symlink__ensure: repoints a link to a directory, and puts nothing inside the directory" {
  mkdir -p "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/directory"
  ln -s "$BATS_TEST_TMPDIR/directory" "$LINK"

  run os__symlink__ensure "$TARGET" "$LINK"
  assert_success

  assert_equal "$(readlink "$LINK")" "$TARGET"
  assert [ ! -e "$BATS_TEST_TMPDIR/directory/tool" ]
}

@test "os__symlink__ensure: fails on a regular file, names it, and leaves it as it is" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf 'mine\n' > "$LINK"

  run os__symlink__ensure "$TARGET" "$LINK"
  assert_failure
  assert_output --partial "$LINK exists and is not a symbolic link"

  assert [ ! -L "$LINK" ]
  assert_equal "$(cat "$LINK")" "mine"
}

@test "os__symlink__ensure: fails, names the path and the target, and does not say linked when the file system makes no link" {
  ln() { return 1; }

  run os__symlink__ensure "$TARGET" "$LINK"
  assert_failure
  assert_output --partial "$LINK could not be made a symbolic link to $TARGET"
  refute_output --partial "linked $LINK"

  assert [ ! -e "$LINK" ]
}

@test "os__symlink__remove: removes a link that has the target" {
  os__symlink__ensure "$TARGET" "$LINK"

  run os__symlink__remove "$TARGET" "$LINK"
  assert_success
  assert_output "unlinked $LINK"

  assert [ ! -L "$LINK" ]
}

@test "os__symlink__remove: leaves a link that has another target" {
  os__symlink__ensure "$OTHER" "$LINK"

  run os__symlink__remove "$TARGET" "$LINK"
  assert_success
  assert_output ""

  assert_equal "$(readlink "$LINK")" "$OTHER"
}

@test "os__symlink__remove: leaves a regular file" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf 'mine\n' > "$LINK"

  run os__symlink__remove "$TARGET" "$LINK"
  assert_success

  assert_equal "$(cat "$LINK")" "mine"
}

@test "os__symlink__remove: succeeds when the path holds nothing" {
  run os__symlink__remove "$TARGET" "$LINK"
  assert_success
  assert_output ""
}
