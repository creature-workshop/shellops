#!/usr/bin/env bats
# Covers lib/git/commits.sh: the commits a branch holds beyond a target, the
# cherry-pick trailer reader, the ancestor test, the patch ids of a range,
# the parent readers a record is matched to its twin by, the amend that
# rewrites the commit at HEAD, the commit of the paths given, the files a commit changes, the trailer reader a record is told by, the empty commit a lease points at, and the committer date its
# age is measured from.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/commits.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A commit dated in the past, so a later cherry-pick of it gets its own
# committer date and therefore its own SHA; picked in the same second as the
# original, an identical commit would come back and read as already on main.
commit_dated() {
  GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" git_w commit -q "$@"
}

# main: seed, then A and B; released: branched at seed, so A and B are what
# the target has and the branch does not.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  git_w config user.email t@t
  git_w config user.name t
  echo seed > "$WORK/file"
  git_w add file
  commit_dated -m seed
  git_w branch released
  echo a > "$WORK/a"
  git_w add a
  commit_dated -m "A: add a"
  echo b > "$WORK/b"
  git_w add b
  commit_dated -m "B: add b"
}

# A commit on released with content nothing on main carries.
side_commit_without_trailer() {
  git_w checkout -q released
  echo side > "$WORK/side"
  git_w add side
  git_w commit -q -m "side work"
  git_w checkout -q main
}

@test "git__side_commits: the empty array when the target holds everything the branch does" {
  run git__side_commits released main
  assert_success
  assert_struct "[]"
}

@test "git__side_commits: the branch's own commits, oldest first" {
  git_w checkout -q released
  echo one > "$WORK/one"; git_w add one; git_w commit -q -m one
  echo two > "$WORK/two"; git_w add two; git_w commit -q -m two
  git_w checkout -q main
  local first second
  first="$(git_w rev-parse released~1)"
  second="$(git_w rev-parse released)"

  run git__side_commits released main
  assert_success
  assert_struct "[\"$first\",\"$second\"]"
}

@test "git__commit_message: prints the subject, a blank line and the body" {
  git_w commit -q --allow-empty -m "Merge branch 'fix/tool' into 'main'" -m "See merge request org/tool!7"

  run git__commit_message HEAD
  assert_success
  assert_output "$(printf "Merge branch 'fix/tool' into 'main'\n\nSee merge request org/tool!7")"
}

@test "git__cherry_pick_source: names the commit a -x pick recorded, nothing otherwise" {
  local b
  b="$(git_w rev-parse main)"
  git_w checkout -q released
  git_w cherry-pick -x "$b"
  git_w checkout -q main

  run git__cherry_pick_source released
  assert_output "$b"

  run git__cherry_pick_source main
  assert_output ""
}

@test "git__is_ancestor: prints the answer" {
  assert_equal "$(git__is_ancestor released main)" true
  assert_equal "$(git__is_ancestor main released)" false
}

@test "git__patch_ids: one id per non-merge commit in the range, the empty array for none" {
  run git__patch_ids main ^released
  assert_success
  @len count "$output"
  assert_equal "$count" 2

  run git__patch_ids released ^main
  assert_struct "[]"
}

@test "git__commits__parent_of: the first parent, nothing for a root commit, and a failure for no commit" {
  assert_equal "$(git__commits__parent_of "$(git_w rev-parse main)")" "$(git_w rev-parse main~1)"
  assert_equal "$(git__commits__parent_of "$(git_w rev-parse released)")" ""

  run git__commits__parent_of nothing-here
  assert_failure
}

@test "git__commits__with_parent: the commits in the range on the parent named, the empty array for none" {
  run git__commits__with_parent "$(git_w rev-parse main~1)" main ^released
  assert_success
  assert_equal "$(json_of "$output")" "[\"$(git_w rev-parse main)\"]"

  run git__commits__with_parent "$(git_w rev-parse main)" main ^released
  assert_struct "[]"
}

@test "git__commits__amend: rewrites HEAD in place with the message and the paths given, and nothing else" {
  printf '{"version":"1"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  git_w commit -q -m "record 1"
  local parent
  parent="$(git_w rev-parse HEAD~1)"
  printf '{"version":"2"}\n' > "$WORK/manifest.json"
  echo x > "$WORK/x"
  git_w add x

  @arr files manifest.json
  run git__commits__amend "record 2" "$files"
  assert_success
  assert_equal "$(git_w rev-parse HEAD~1)" "$parent"
  assert_equal "$(git_w log -1 --format=%s)" "record 2"
  run git_w show --name-only --format= HEAD
  assert_output "manifest.json"
  run git_w status --porcelain
  assert_output "A  x"
}

@test "git__commits__write: commits the paths given on top of HEAD, a new file among them, and nothing else" {
  local parent
  parent="$(git_w rev-parse HEAD)"
  mkdir "$WORK/session"
  echo notes > "$WORK/session/notes.md"
  echo x > "$WORK/x"
  git_w add x

  @arr paths session
  run git__commits__write "session 1" "$paths"
  assert_success
  assert_equal "$(git_w rev-parse HEAD~1)" "$parent"
  assert_equal "$(git_w log -1 --format=%s)" "session 1"
  run git_w show --name-only --format= HEAD
  assert_output "session/notes.md"
  run git_w status --porcelain
  assert_output "A  x"
}

@test "git__commits__write: fails and leaves HEAD where it was when the paths hold nothing new" {
  local head
  head="$(git_w rev-parse HEAD)"
  mkdir "$WORK/session"
  echo notes > "$WORK/session/notes.md"
  @arr paths session
  git__commits__write "session 1" "$paths"
  head="$(git_w rev-parse HEAD)"

  run git__commits__write "session 1 again" "$paths"
  assert_failure
  assert_equal "$(git_w rev-parse HEAD)" "$head"
}

@test "git__commits__trailer: the trailer's value, the last of several, nothing without one, and a failure for no commit" {
  git_w commit -q --allow-empty -m "record" -m "Release-Record: 1.2.0-beta.1"
  assert_equal "$(git__commits__trailer HEAD Release-Record)" "1.2.0-beta.1"
  git_w commit -q --allow-empty -m "record twice" -m "Release-Record: 1.2.0-beta.1
Release-Record: 1.2.0-rc.1"
  assert_equal "$(git__commits__trailer HEAD Release-Record)" "1.2.0-rc.1"
  assert_equal "$(git__commits__trailer HEAD~2 Release-Record)" ""

  run git__commits__trailer nothing-here Release-Record
  assert_failure
}

@test "git__commits__empty: a root commit holding no files, then one on it carrying a trailer, and the checkout unmoved" {
  head="$(git_w rev-parse HEAD)"

  root="$(git__commits__empty "lease: root")"
  assert_equal "$(git_w rev-list --parents -n 1 "$root")" "$root"
  assert_equal "$(git_w log -1 --format=%s "$root")" "lease: root"
  assert_equal "$(git_w show --name-only --format= "$root")" ""

  child="$(git__commits__empty "lease: child

Tick: 42" "$root")"
  assert_equal "$(git_w rev-parse "$child^")" "$root"
  assert_equal "$(git__commits__trailer "$child" Tick)" 42
  assert_equal "$(git_w rev-parse HEAD)" "$head"
}

@test "git__commits__committed_at: the committer date as epoch seconds, and a failure for no commit" {
  GIT_COMMITTER_DATE="@1790000000 +0000" git_w commit -q --allow-empty -m dated

  run git__commits__committed_at HEAD
  assert_success
  assert_output 1790000000

  run git__commits__committed_at nothing-here
  assert_failure
}

@test "git__commits__fork_point: the commit two branches last met at" {
  git_w checkout -q -b feat
  git_w commit -q --allow-empty -m feat
  git_w checkout -q main
  git_w commit -q --allow-empty -m trunk

  assert_equal "$(git__commits__fork_point feat main)" "$(git_w rev-parse main~1)"
  assert_equal "$(git__commits__fork_point main feat)" "$(git_w rev-parse main~1)"
}

@test "git__commits__fork_point: a commit the clone does not hold fails and prints nothing" {
  run git__commits__fork_point never-fetched main
  assert_failure
  assert_output ""
}

@test "git__commit_files: a commit's files against its first parent, a root commit's adds, a merge's first-parent side, and a failure for no commit" {
  run git__commit_files main
  assert_success
  assert_struct '["b"]'

  run git__commit_files "$(git_w rev-list --max-parents=0 main)"
  assert_struct '["file"]'

  side_commit_without_trailer
  git_w merge -q --no-ff released -m "merge released"
  run git__commit_files main
  assert_struct '["side"]'

  run git__commit_files nothing-here
  assert_failure
}
