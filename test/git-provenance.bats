#!/usr/bin/env bats
# Covers lib/git/provenance.sh: the verdict a forced branch move reads
# before it runs, over the git primitives covered in test/git-commits.bats,
# including the twin vouch a rewritten version record earns (ADR 000034).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/provenance.sh"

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

@test "git__provenance: clean with no side commits" {
  run git__provenance released main
  assert_success
  assert_equal "$(json_of "$output")" '{"clean":true,"commits":0}'
}

@test "git__provenance: a -x pick of a commit the target holds is vouched for" {
  git_w checkout -q released
  git_w cherry-pick -x "$(git_w rev-parse main)"
  git_w checkout -q main

  run git__provenance released main
  assert_success
  assert_equal "$(json_of "$output")" '{"clean":true,"commits":1}'
}

@test "git__provenance: a pick without -x passes on its patch when the target carries it" {
  git_w checkout -q released
  git_w cherry-pick "$(git_w rev-parse main~1)"
  git_w checkout -q main

  run git__provenance released main
  assert_success
  assert_equal "$(json_of "$output")" '{"clean":true,"commits":1}'
}

@test "git__provenance: work the target never received stops the move and is named" {
  side_commit_without_trailer
  local sha
  sha="$(git_w rev-parse released)"

  run git__provenance released main
  assert_success
  @get clean "$output" '.clean'
  assert_equal "$clean" false
  @get commit "$output" '.commit'
  assert_equal "$commit" "$sha"
  @get reason "$output" '.reason'
  assert_equal "$reason" "no-trailer"
}

@test "git__provenance: a -x pick from somewhere other than the target is refused" {
  git_w checkout -q -b feature main
  echo f > "$WORK/f"; git_w add f; commit_dated -m "feature work"
  local f
  f="$(git_w rev-parse feature)"
  git_w checkout -q released
  git_w cherry-pick -x "$f"
  local sha
  sha="$(git_w rev-parse released)"
  git_w checkout -q main

  run git__provenance released main
  assert_success
  @get clean "$output" '.clean'
  assert_equal "$clean" false
  @get commit "$output" '.commit'
  assert_equal "$commit" "$sha"
  @get reason "$output" '.reason'
  assert_equal "$reason" "not-ancestor"
}

@test "git__provenance: the first offender is named when a vouched pick sits before it" {
  git_w checkout -q released
  git_w cherry-pick -x "$(git_w rev-parse main~1)"
  git_w checkout -q main
  side_commit_without_trailer
  local sha
  sha="$(git_w rev-parse released)"

  run git__provenance released main
  @get clean "$output" '.clean'
  assert_equal "$clean" false
  @get commit "$output" '.commit'
  assert_equal "$commit" "$sha"
}

# released at a version record on top of main's tip, and main at a second
# record on the same parent: what a climb leaves behind when it rewrites its
# record in place (ADR 000034).
rewritten_record() {
  git_w checkout -q released
  git_w reset -q --hard main
  printf '{"version":"1"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  commit_dated -m "record 1"
  git_w checkout -q main
  printf '{"version":"2"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  git_w commit -q -m "record 2"
}

@test "git__provenance: a record the target rewrote in the masked files alone vouches for the one the branch holds" {
  rewritten_record

  @arr files manifest.json
  run git__provenance released main "$files"
  assert_success
  assert_equal "$(json_of "$output")" '{"clean":true,"commits":1}'
}

@test "git__provenance: a twin vouches for nothing when no file is masked" {
  rewritten_record
  local sha
  sha="$(git_w rev-parse released)"

  run git__provenance released main
  @get clean "$output" '.clean'
  assert_equal "$clean" false
  @get commit "$output" '.commit'
  assert_equal "$commit" "$sha"
}

@test "git__provenance: a twin vouches for nothing outside the masked files, and the reason says so" {
  rewritten_record
  git_w checkout -q released
  echo side > "$WORK/side"
  git_w add side
  git_w commit -q --amend -m "record 1 and side work"
  local sha
  sha="$(git_w rev-parse released)"
  git_w checkout -q main

  @arr files manifest.json
  run git__provenance released main "$files"
  @get clean "$output" '.clean'
  assert_equal "$clean" false
  @get commit "$output" '.commit'
  assert_equal "$commit" "$sha"
  @get reason "$output" '.reason'
  assert_equal "$reason" "no-trailer"
}

# released at a release commit of main's previous commit, and main one
# landing further on: what a promotion finds on a tier branch at the next
# landing (ADR 000044).
earlier_release_commit() {
  git_w checkout -q released
  git_w reset -q --hard main~1
  printf '{"version":"1"}\n' > "$WORK/manifest.json"
  git_w add manifest.json
  commit_dated -m "release 1"
  git_w checkout -q main
}

@test "git__provenance: a release commit of an earlier landing passes when it changes the masked files alone" {
  earlier_release_commit

  @arr at16 manifest.json
  run git__provenance released main "$at16"
  assert_success
  assert_equal "$(json_of "$output")" '{"clean":true,"commits":1}'
}

@test "git__provenance: a release commit of an earlier landing that also changes another file is refused" {
  earlier_release_commit
  git_w checkout -q released
  echo side > "$WORK/side"
  git_w add side
  git_w commit -q --amend -m "release 1 and side work"
  local sha
  sha="$(git_w rev-parse released)"
  git_w checkout -q main

  @arr at17 manifest.json
  run git__provenance released main "$at17"
  @get at18 "$output" '.clean'
  assert_equal "$at18" false
  @get at19 "$output" '.commit'
  assert_equal "$at19" "$sha"
}

@test "git__provenance__reason_text: spells each reason out for a person" {
  assert_equal "$(git__provenance__reason_text no-trailer)" "no cherry-pick trailer, no commit on the target carries the same patch, none shares its parent and differs from it in the version files alone, and it changes more than the version files of a commit the target holds"
  assert_equal "$(git__provenance__reason_text not-ancestor)" "the cherry-pick source is not an ancestor of the target"
}
