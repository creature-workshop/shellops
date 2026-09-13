#!/usr/bin/env bats
# Covers lib/promotion/provenance.sh: the verdict a forced branch move reads
# before it runs, over the git primitives covered in test/git-commits.bats.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/promotion/provenance.sh"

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

@test "promotion_provenance: clean with no side commits" {
  run promotion_provenance released main
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"clean":true,"commits":0}'
}

@test "promotion_provenance: a -x pick of a commit the target holds is vouched for" {
  git_w checkout -q released
  git_w cherry-pick -x "$(git_w rev-parse main)"
  git_w checkout -q main

  run promotion_provenance released main
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"clean":true,"commits":1}'
}

@test "promotion_provenance: a pick without -x passes on its patch when the target carries it" {
  git_w checkout -q released
  git_w cherry-pick "$(git_w rev-parse main~1)"
  git_w checkout -q main

  run promotion_provenance released main
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '{"clean":true,"commits":1}'
}

@test "promotion_provenance: work the target never received stops the move and is named" {
  side_commit_without_trailer
  local sha
  sha="$(git_w rev-parse released)"

  run promotion_provenance released main
  assert_success
  assert_equal "$(@get "$output" '.clean')" false
  assert_equal "$(@get "$output" '.commit')" "$sha"
  assert_equal "$(@get "$output" '.reason')" "no cherry-pick trailer, and no commit on the target carries the same patch"
}

@test "promotion_provenance: a -x pick from somewhere other than the target is refused" {
  git_w checkout -q -b feature main
  echo f > "$WORK/f"; git_w add f; commit_dated -m "feature work"
  local f
  f="$(git_w rev-parse feature)"
  git_w checkout -q released
  git_w cherry-pick -x "$f"
  local sha
  sha="$(git_w rev-parse released)"
  git_w checkout -q main

  run promotion_provenance released main
  assert_success
  assert_equal "$(@get "$output" '.clean')" false
  assert_equal "$(@get "$output" '.commit')" "$sha"
  assert_equal "$(@get "$output" '.reason')" "the cherry-pick source is not an ancestor of the target"
}

@test "promotion_provenance: the first offender is named when a vouched pick sits before it" {
  git_w checkout -q released
  git_w cherry-pick -x "$(git_w rev-parse main~1)"
  git_w checkout -q main
  side_commit_without_trailer
  local sha
  sha="$(git_w rev-parse released)"

  run promotion_provenance released main
  assert_equal "$(@get "$output" '.clean')" false
  assert_equal "$(@get "$output" '.commit')" "$sha"
}
