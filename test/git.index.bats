#!/usr/bin/env bats
# lib/git/index: a directory in a repository, its own or one above it, is
# told from one in none with the shell's builtins alone; and the index's
# files and entries under a path read back, with nothing where git cannot
# read.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/index.sh"
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO/lib/deep" "$REPO/lib/x"
  git -C "$REPO" init --quiet
  printf 'a\n' > "$REPO/lib/a.sh"
  printf 'b\n' > "$REPO/lib/deep/b.sh"
  printf 'loose\n' > "$REPO/lib/x/loose.sh"
  git -C "$REPO" add lib/a.sh lib/deep/b.sh
}

@test "git__index__present: a repository, a directory inside one, and a directory in none" {
  run git__index__present "$REPO"
  assert_success
  run git__index__present "$REPO/lib/deep"
  assert_success
  mkdir -p "$BATS_TEST_TMPDIR/plain/sub"
  run git__index__present "$BATS_TEST_TMPDIR/plain/sub"
  assert_failure
}

@test "git__index__files and git__index__entries: the index's files and entries under a path, never a file the index does not hold, and nothing where git cannot read" {
  run git__index__files "$REPO" lib
  assert_success
  assert_output "lib/a.sh
lib/deep/b.sh"

  run git__index__entries "$REPO" lib/deep
  assert_success
  assert_line --index 0 --regexp '^100644 [0-9a-f]{40} 0	lib/deep/b\.sh$'

  run git__index__files "$BATS_TEST_TMPDIR/plain" lib
  assert_failure
  assert_output ""
}
