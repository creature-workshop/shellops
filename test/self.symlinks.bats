#!/usr/bin/env bats
# lib/self/symlinks: self__symlinks__ensure makes the symbolic link that
# each record asks for, inside the record's repository and with a relative
# target, so the repository can move with its cache. It repoints the link
# of another commit, leaves a link that is right as it is, and fails on a
# path that is outside the repository or that has a file or a directory.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/symlinks.sh"

  ROOT="$BATS_TEST_TMPDIR/host"
  TREE="$ROOT/.ops/cache/look/61a6"
  mkdir -p "$TREE"
  println look > "$TREE/workshop.sty"
}

@test "self__symlinks__ensure: links a tree at a path inside the repository, by a relative path the repository can move with, and repoints the link of another commit" {
  self__symlinks__ensure "$ROOT|src/look|$ROOT/.ops/cache/look/0000"
  self__symlinks__ensure "$ROOT|src/look|$TREE"

  assert_equal "$(readlink "$ROOT/src/look")" "../.ops/cache/look/61a6"
  mv "$ROOT" "$BATS_TEST_TMPDIR/moved"
  assert_equal "$(cat "$BATS_TEST_TMPDIR/moved/src/look/workshop.sty")" "look"
}

@test "self__symlinks__ensure: a path of one segment is linked at the root of the repository" {
  self__symlinks__ensure "$ROOT|look|$TREE"

  assert_equal "$(readlink "$ROOT/look")" ".ops/cache/look/61a6"
}

@test "self__symlinks__ensure: makes the link of every record, and does nothing for no records" {
  self__symlinks__ensure ""
  self__symlinks__ensure "$ROOT|src/look|$TREE
$ROOT|vendor/deep/look|$TREE
"

  assert_equal "$(readlink "$ROOT/src/look")" "../.ops/cache/look/61a6"
  assert_equal "$(readlink "$ROOT/vendor/deep/look")" "../../.ops/cache/look/61a6"
}

@test "self__symlinks__ensure: fails on a path that is absolute or has .. in it, and links nothing" {
  for __path in /tmp/look ../look src/../../look src/..; do
    run self__symlinks__ensure "$ROOT|$__path|$TREE"
    assert_failure
    assert_output --partial "A tree cannot be linked at $__path: the path has to be inside the repository"
  done
  assert [ ! -e "$BATS_TEST_TMPDIR/look" ]
}

@test "self__symlinks__ensure: fails on a path where a directory or a file is, and leaves it as it is" {
  mkdir -p "$ROOT/src/look"
  println kept > "$ROOT/src/look/notes.txt"

  run self__symlinks__ensure "$ROOT|src/look|$TREE"
  assert_failure
  assert_output --partial "$ROOT/src/look exists and is not a symbolic link"
  assert_equal "$(cat "$ROOT/src/look/notes.txt")" "kept"

  run self__symlinks__ensure "$ROOT|src/look/notes.txt|$TREE"
  assert_failure
  assert_equal "$(cat "$ROOT/src/look/notes.txt")" "kept"
}
