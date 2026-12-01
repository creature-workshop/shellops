#!/usr/bin/env bats
# Covers the lib/git readers that answer questions about a commit range.
#
# Each case builds a throwaway repository and points GIT_REPO at it, which is
# how the module is told which repository to read.
#
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh"

  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.email test@test.local
  git -C "$REPO" config user.name Test

  export GIT_REPO="$REPO"
}

# Adds a commit whose subject is $1 and whose body is the remaining arguments.
commit() {
  git -C "$REPO" commit --allow-empty -q -m "$1" ${2+-m "$2"}
}

@test "git__commit_text: reads the subject and body of every commit in range" {
  commit "initial"
  local before
  before="$(git -C "$REPO" rev-parse HEAD)"
  commit "feat: the thing" "Closes ABC-1."

  run git__commit_text "${before}..HEAD"

  assert_success
  assert_line "feat: the thing"
  assert_line "Closes ABC-1."
  refute_line "initial"
}

@test "git__commit_text: a range git cannot resolve reads as no text" {
  commit "initial"

  run git__commit_text "deadbeef..HEAD"

  assert_success
  assert_output ""
}

@test "git__commit_text: an empty range reads as no text" {
  commit "initial"

  run git__commit_text "HEAD..HEAD"

  assert_success
  assert_output ""
}

@test "git__recent_range: names the commit that many back, ending at HEAD" {
  commit "one"
  local base
  base="$(git -C "$REPO" rev-parse HEAD)"
  commit "two"
  commit "three"

  run git__recent_range 2

  assert_success
  assert_output "${base}..HEAD"
}

@test "git__recent_range: a history shorter than the depth has no range" {
  commit "one"
  commit "two"

  run git__recent_range 10

  assert_success
  assert_output ""
}

@test "git__recent_range: the range it prints is one git can read" {
  commit "one"
  commit "two: the subject"

  run git__commit_text "$(git__recent_range 1)"

  assert_success
  assert_line "two: the subject"
}

@test "git__show_file: prints the file as it stood at the ref" {
  printf 'one\n' > "$REPO/notes.txt"
  git -C "$REPO" add notes.txt
  commit "one"
  local before
  before="$(git -C "$REPO" rev-parse HEAD)"
  printf 'two\n' > "$REPO/notes.txt"
  git -C "$REPO" add notes.txt
  commit "two"

  run git__show_file "$before" notes.txt

  assert_success
  assert_output "one"
}

@test "git__show_file: a path absent at the ref prints nothing" {
  commit "initial"

  run git__show_file HEAD notes.txt

  assert_success
  assert_output ""
}

@test "git__index_path: an absolute path becomes the one the index knows" {
  run git__index_path "$REPO/lib/thing.sh"

  assert_success
  assert_output "lib/thing.sh"
}

@test "git__index_path: a path already relative is left alone" {
  run git__index_path "lib/thing.sh"

  assert_success
  assert_output "lib/thing.sh"
}

@test "git__index_path: the result is a path git show can read from the index" {
  mkdir -p "$REPO/lib"
  printf 'x\n' > "$REPO/lib/thing.sh"
  git -C "$REPO" add lib/thing.sh

  run git -C "$REPO" show ":$(git__index_path "$REPO/lib/thing.sh")"

  assert_success
  assert_output "x"
}

@test "git__staged_added_files: the paths the staged diff adds, and neither a staged edit nor a staged rename" {
  mkdir -p "$REPO/lib"
  printf 'a\n' > "$REPO/lib/edited.sh"
  printf 'one\ntwo\nthree\n' > "$REPO/lib/moved.sh"
  git -C "$REPO" add -A
  commit "base"

  printf 'b\n' > "$REPO/lib/edited.sh"
  git -C "$REPO" mv lib/moved.sh lib/renamed.sh
  printf 'n\n' > "$REPO/lib/new.sh"
  git -C "$REPO" add -A

  run git__staged_added_files

  assert_success
  assert_output "lib/new.sh"
}

@test "git__staged_added_files: nothing when the staged diff adds no file" {
  commit "base"

  run git__staged_added_files

  assert_success
  assert_output ""
}

@test "git__diff_name_status: one status-and-path line per file that differs between the two trees, a rename as its delete and its add" {
  mkdir -p "$REPO/lib"
  printf 'a\n' > "$REPO/lib/a.sh"
  printf 'b\n' > "$REPO/lib/b.sh"
  printf 'd\n' > "$REPO/lib/d.sh"
  git -C "$REPO" add -A
  commit "base"
  local base
  base="$(git -C "$REPO" rev-parse HEAD)"
  printf 'aa\n' > "$REPO/lib/a.sh"
  printf 'n\n' > "$REPO/lib/new.sh"
  git -C "$REPO" mv lib/b.sh lib/moved.sh
  git -C "$REPO" rm -q lib/d.sh
  git -C "$REPO" add -A
  commit "head"

  run git__diff_name_status "$base" HEAD

  assert_success
  assert_output "$(printf 'M\tlib/a.sh\nD\tlib/b.sh\nD\tlib/d.sh\nA\tlib/moved.sh\nA\tlib/new.sh')"
}

@test "git__changed_lines: one added-removed-path line for each file a commit changed, a merge counted as what it merged" {
  printf 'a\n' > "$REPO/a.txt"
  git -C "$REPO" add -A
  commit "base"
  local base
  base="$(git -C "$REPO" rev-parse HEAD)"
  git -C "$REPO" checkout -q -b topic
  printf 'a\nb\nc\n' > "$REPO/a.txt"
  git -C "$REPO" add -A
  commit "more lines"
  git -C "$REPO" checkout -q main
  git -C "$REPO" merge -q --no-ff -m "Merge branch 'topic'" topic
  printf 'n\n' > "$REPO/new.txt"
  git -C "$REPO" add -A
  commit "a new file"

  run printing git__changed_lines "$base..HEAD" '^Release-Record: '

  assert_success
  assert_output "$(printf '1\t0\tnew.txt\n2\t0\ta.txt')"
}

@test "git__changed_lines: leaves out a commit whose message matches the pattern" {
  commit "base"
  local base
  base="$(git -C "$REPO" rev-parse HEAD)"
  printf 'a\n' > "$REPO/a.txt"
  git -C "$REPO" add -A
  commit "a file"
  printf '1\n' > "$REPO/version"
  git -C "$REPO" add -A
  commit "chore: release 1" "Release-Record: 1"

  run printing git__changed_lines "$base..HEAD" '^Release-Record: '

  assert_success
  assert_output "$(printf '1\t0\ta.txt')"
}

@test "git__changed_lines: fails for a range that git cannot resolve" {
  commit "base"

  run printing git__changed_lines "no-such-ref..HEAD" '^Release-Record: '

  assert_failure
}

@test "git__current_branch: reads the checked-out branch" {
  commit "initial"
  git -C "$REPO" switch -q -c feat/some-slug

  run git__current_branch

  assert_success
  assert_output "feat/some-slug"
}

@test "git__current_branch: a detached HEAD has no branch, and that is not a failure" {
  commit "initial"
  git -C "$REPO" checkout -q --detach HEAD

  run git__current_branch

  assert_success
  assert_output ""
}

# Lays the same small tree under $1: two areas whose names sort the other way
# round from the order they are created in, and a hidden file.
lay_tree() {
  mkdir -p "$1/vendor/bar/src" "$1/crates/foo/src" "$1/.hidden"
  printf 'b\n' > "$1/vendor/bar/src/lib.rs"
  printf 'a\n' > "$1/crates/foo/src/lib.rs"
  printf 'x\n' > "$1/.hidden/x"
  printf 'z\n' > "$1/Cargo.toml"
}

@test "git__tracked_files: a plain directory lists in byte order, hidden paths pruned" {
  local dir="$BATS_TEST_TMPDIR/plain"
  lay_tree "$dir"

  run git__tracked_files "$dir"

  assert_success
  assert_output "$(printf 'Cargo.toml\ncrates/foo/src/lib.rs\nvendor/bar/src/lib.rs')"
}

@test "git__tracked_files: a plain directory and a work tree list the same tree in the same order" {
  local dir="$BATS_TEST_TMPDIR/plain"
  lay_tree "$dir"
  lay_tree "$REPO"
  git -C "$REPO" add -A
  git -C "$REPO" rm -q --cached -r .hidden

  local plain tracked
  plain="$(git__tracked_files "$dir")"
  tracked="$(git__tracked_files "$REPO")"

  assert_equal "$plain" "$tracked"
}

@test "git__info_exclude: names the repository's exclude file for a directory inside it" {
  mkdir -p "$REPO/crate"

  run git__info_exclude "$REPO/crate"
  assert_success
  assert_output "$REPO/.git/info/exclude"
}

@test "git__info_exclude: prints nothing for a directory outside any repository" {
  mkdir -p "$BATS_TEST_TMPDIR/outside"

  run git__info_exclude "$BATS_TEST_TMPDIR/outside"
  assert_success
  assert_output ""
}

@test "git__repository_readable: true for a repository" {
  run git__repository_readable
  assert_success
  assert_output true
}

@test "git__repository_readable: false for a directory that is not a repository" {
  mkdir -p "$BATS_TEST_TMPDIR/outside"

  GIT_REPO="$BATS_TEST_TMPDIR/outside" run git__repository_readable
  assert_success
  assert_output false
}

@test "git__repository_readable: false when git cannot be run" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nexit 127\n' > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"

  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run git__repository_readable
  assert_success
  assert_output false
}

@test "git__commit_of and git__tree_of: the commit and tree a ref resolves to, and nothing for a ref that is none" {
  commit "initial"
  git -C "$REPO" -c tag.gpgSign=false tag t1

  assert_equal "$(git__commit_of t1)" "$(git -C "$REPO" rev-parse HEAD)"
  assert_equal "$(git__tree_of t1)" "$(git -C "$REPO" rev-parse 'HEAD^{tree}')"

  run git__commit_of nothing-here
  assert_failure
  run git__tree_of nothing-here
  assert_failure
}

@test "git__trees_match: an empty commit on top of a tag still holds its tree; a file added does not" {
  commit "initial"
  git -C "$REPO" -c tag.gpgSign=false tag t1
  commit "promote: 1.0.0"
  assert_equal "$(git__trees_match HEAD t1)" true

  echo x > "$REPO/x"
  git -C "$REPO" add x
  git -C "$REPO" commit -q -m "add x"
  assert_equal "$(git__trees_match HEAD t1)" false

  run git__trees_match HEAD nothing-here
  assert_failure
}

@test "git__file_at: a file as a ref holds it, and a refusal for one it does not" {
  echo '{"latest":"1.0.0"}' > "$REPO/manifest.json"
  git -C "$REPO" add manifest.json
  git -C "$REPO" commit -q -m "manifest"
  git -C "$REPO" -c tag.gpgSign=false tag t1
  echo '{"latest":"1.1.0"}' > "$REPO/manifest.json"
  git -C "$REPO" commit -q -am "bump"

  assert_equal "$(json_of "$(git__file_at t1 manifest.json)")" '{"latest":"1.0.0"}'
  assert_equal "$(json_of "$(git__file_at HEAD manifest.json)")" '{"latest":"1.1.0"}'

  run git__file_at t1 nothing.json
  assert_failure
}

# A commit rewriting manifest.json to $1 alone.
record() {
  printf '{"version":"%s"}\n' "$1" > "$REPO/manifest.json"
  git -C "$REPO" add manifest.json
  git -C "$REPO" commit -q -m "record $1"
}

@test "git__differing_files: the paths two trees differ in, and the empty array for none" {
  commit "initial"
  git -C "$REPO" -c tag.gpgSign=false tag t1
  record 1
  echo x > "$REPO/x"
  git -C "$REPO" add x
  git -C "$REPO" commit -q -m "add x"

  run git__differing_files t1 HEAD
  assert_success
  assert_equal "$(json_of "$output")" '["manifest.json","x"]'

  run git__differing_files HEAD HEAD
  assert_struct "[]"

  run git__differing_files HEAD nothing-here
  assert_failure
}

@test "git__added_upstream: the paths a ref added under a folder since HEAD forked, a rename under its new name, and nothing for no ref" {
  mkdir -p "$REPO/docs"
  echo a > "$REPO/docs/a"
  git -C "$REPO" add docs
  git -C "$REPO" commit -q -m "fork point"
  git -C "$REPO" branch upstream
  echo mine > "$REPO/docs/mine"
  git -C "$REPO" add docs
  git -C "$REPO" commit -q -m "mine"

  git -C "$REPO" checkout -q upstream
  git -C "$REPO" mv docs/a docs/b
  echo theirs > "$REPO/docs/theirs"
  echo elsewhere > "$REPO/elsewhere"
  git -C "$REPO" add docs elsewhere
  git -C "$REPO" commit -q -m "theirs"
  git -C "$REPO" checkout -q main

  run git__added_upstream upstream docs
  assert_success
  assert_output "$(printf 'docs/b\ndocs/theirs')"

  run git__added_upstream nothing-here docs
  assert_success
  assert_output ""
}

@test "git__trees_match_outside: a difference in a masked file alone matches, any other does not, and a masked path may be absolute" {
  record 1
  git -C "$REPO" -c tag.gpgSign=false tag r1
  record 2
  @arr files manifest.json
  assert_equal "$(git__trees_match_outside r1 HEAD "$files")" true
  @arr value "$REPO/manifest.json"
  assert_equal "$(git__trees_match_outside r1 HEAD "$value")" true
  @arr empty
  assert_equal "$(git__trees_match_outside r1 HEAD "$empty")" false

  echo x > "$REPO/x"
  git -C "$REPO" add x
  git -C "$REPO" commit -q -m "add x"
  @arr files manifest.json
  assert_equal "$(git__trees_match_outside r1 HEAD "$files")" false

  @arr empty
  run git__trees_match_outside r1 nothing-here "$empty"
  assert_failure
}

@test "git__files_at: every path the ref's tree holds from the root, the empty array for a tree holding none, and a failure for no ref" {
  commit "initial"
  @arr empty
  assert_equal "$(git__files_at HEAD)" "$empty"

  mkdir -p "$REPO/d"
  printf 'a\n' > "$REPO/a.txt"
  printf 'b\n' > "$REPO/d/b.txt"
  git -C "$REPO" add -A
  commit "files"
  files="$(git__files_at HEAD)"
  @get first "$files" '.[0]'
  assert_equal "$first" a.txt
  @get second "$files" '.[1]'
  assert_equal "$second" d/b.txt
  @get third "$files" '.[2]'
  assert_equal "$third" null

  run git__files_at nope
  assert_failure
}

@test "git__is_shallow: true for a clone whose history stops short of its root, and false for a full one" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  printf 'one\n' > "$SEED/one"
  git -C "$SEED" add one
  git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m one
  printf 'two\n' > "$SEED/two"
  git -C "$SEED" add two
  git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m two
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"

  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__is_shallow
  assert_output "true"
  GIT_REPO="$SEED" run git__is_shallow
  assert_output "false"
}

@test "git__history_reaches: a full clone reaches any date, and a shallow clone only a date its boundary is at or before" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  printf 'one\n' > "$SEED/one"
  git -C "$SEED" add one
  git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m one
  printf 'two\n' > "$SEED/two"
  git -C "$SEED" add two
  git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m two
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"

  GIT_REPO="$SEED" run git__history_reaches 1970-01-01T00:00:00Z
  assert_output "true"
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches 1970-01-01T00:00:00Z
  assert_output "false"
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches "$(date -u -d '+1 day' +%Y-%m-%dT%H:%M:%SZ)"
  assert_output "true"
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches not-a-date
  assert_failure
}

@test "git__commit_count: the commits a walk from the ref meets, and non-zero for a ref that resolves to none" {
  commit "initial"
  commit "second"
  run git__commit_count HEAD
  assert_success
  assert_output "2"
  run git__commit_count no-such-ref
  assert_failure
}
