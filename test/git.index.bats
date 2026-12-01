#!/usr/bin/env bats
# lib/git/index: a directory in a repository, its own or one above it, is
# told from one in none with the shell's builtins alone; the index's files
# and entries under a path read back, with nothing where git cannot read;
# each entry is listed with how its file stands in the working tree; and a
# file's text as it stands has the blob id git would record for it.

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

@test "git__index__states: every entry under H, an edited file again under C, a removed file again under C and R, and nothing where git cannot read" {
  printf 'edited\n' >> "$REPO/lib/a.sh"
  rm "$REPO/lib/deep/b.sh"

  run git__index__states "$REPO" lib
  assert_success
  assert_line --regexp '^H 100644 [0-9a-f]{40} 0	lib/a\.sh$'
  assert_line --regexp '^C 100644 [0-9a-f]{40} 0	lib/a\.sh$'
  assert_line --regexp '^H 100644 [0-9a-f]{40} 0	lib/deep/b\.sh$'
  assert_line --regexp '^C 100644 [0-9a-f]{40} 0	lib/deep/b\.sh$'
  assert_line --regexp '^R 100644 [0-9a-f]{40} 0	lib/deep/b\.sh$'
  refute_line --partial 'loose.sh'

  run git__index__states "$BATS_TEST_TMPDIR/plain" lib
  assert_failure
  assert_output ""
}

@test "git__index__states: git looks at no file outside the path" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  mkdir -p "$REPO/docs"
  printf 'c\n' > "$REPO/docs/c.md"
  git -C "$REPO" add docs/c.md

  # shellcheck disable=SC2016  # the inner shell expands them
  strace -f -o "$BATS_TEST_TMPDIR/trace" sh -c '. "$1"; git__index__states "$2" lib' sh "$SHELLOPS_DIR/lib/git/index.sh" "$REPO"

  run cat "$BATS_TEST_TMPDIR/trace"
  assert_output --partial '"lib/a.sh"'
  refute_output --partial '"docs/c.md"'
}

@test "git__index__blob_ids: the id git would record for each file's text as it stands, in the order asked, and nothing for no path" {
  __staged="$(git -C "$REPO" hash-object "$REPO/lib/a.sh")"
  printf 'edited\n' >> "$REPO/lib/a.sh"

  __ids="$(printf 'lib/deep/b.sh\nlib/a.sh\n' | git__index__blob_ids "$REPO")"
  assert_equal "$__ids" "$(git -C "$REPO" hash-object "$REPO/lib/deep/b.sh")
$(git -C "$REPO" hash-object "$REPO/lib/a.sh")"
  assert [ "${__ids##*
}" != "$__staged" ]

  assert_equal "$(printf '' | git__index__blob_ids "$REPO")" ""
}

@test "git__index__refresh: git opens a file written in the same second as the index, and no file once the index is refreshed" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  touch -r "$REPO/lib/a.sh" "$REPO/.git/index"
  run strace -f -e trace=openat -o /dev/stdout git -C "$REPO" ls-files -m -- lib/
  assert_output --partial '"lib/a.sh"'

  sleep 1
  run git__index__refresh "$REPO"
  assert_success
  run strace -f -e trace=openat -o /dev/stdout git -C "$REPO" ls-files -m -- lib/
  refute_output --partial '"lib/a.sh"'

  run git__index__refresh "$BATS_TEST_TMPDIR/plain"
  assert_failure
}
