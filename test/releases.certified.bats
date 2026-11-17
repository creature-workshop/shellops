#!/usr/bin/env bats
# Covers lib/releases/_certified.sh: the write that advances certified to a
# record, its first advance on the record alone and every later one on the
# previous head and the record, the stamp check that refuses a record off
# the trunk or differing outside the version files, and the advance landing
# with the record's tag through the atomic publish.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/fixtures.sh"
  import "$SHELLOPS_DIR/lib/releases/_certified.sh"

  ORIGIN="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/origin.git")"
  WORK="$(git__fixture_clone "$ORIGIN" "$BATS_TEST_TMPDIR/work")"
  json_file_with "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json" '."version-format"' '"counter"'
  releases__record__set_latest 0.67.0-dev "$WORK"
  git_w add manifest.json .ops/lock
  git_w commit -q -m "merge: the candidate"
  git_w push -q origin main
  CANDIDATE="$(git_w rev-parse HEAD)"
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
  @obj __manifest__API_CACHE
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

land() {
  echo "$1" >> "$WORK/file"
  git_w add file
  git_w commit -q -m "merge: $1"
  git_w push -q origin main
}

origin_certified() {
  git -C "$WORK" ls-remote origin refs/heads/certified | cut -f1
}

parents_of() {
  git_w rev-list --parents -n 1 "$1" | cut -d' ' -f2- -s
}

@test "releases__certified__write: the first advance is the record's tree on the record alone, expecting no certified on origin" {
  RECORD="$(releases__record__write "$CANDIDATE" 0.67.0-1.rc)"
  @get COMMIT "$RECORD" '.commit'

  WRITE="$(releases__certified__write "$RECORD")"
  @get ref "$WRITE" '.ref'
  assert_equal "$ref" "refs/heads/certified"
  @get expected "$WRITE" '.expected'
  assert_equal "$expected" ""
  @get ADVANCE "$WRITE" '.commit'
  assert_equal "$(git_w rev-parse "$ADVANCE^{tree}")" "$(git_w rev-parse "$COMMIT^{tree}")"
  assert_equal "$(parents_of "$ADVANCE")" "$COMMIT"
  assert_equal "$(git_w log -1 --format=%s "$ADVANCE")" "certified: 0.67.0-1.rc"
}

@test "releases__certified__write: a later advance sits on the previous head and the new record, and lands with the tag in one push" {
  FIRST="$(releases__record__write "$CANDIDATE" 0.67.0-1.rc)"
  FIRST_WRITE="$(releases__certified__write "$FIRST")"
  @arr list "$FIRST_WRITE"
  run releases__record__publish origin "$FIRST" "$list"
  assert_output "true"
  certified_head="$(origin_certified)"
  @get commit "$FIRST_WRITE" '.commit'
  assert_equal "$certified_head" "$commit"

  land one
  NEXT="$(git_w rev-parse HEAD)"
  SECOND="$(releases__record__write "$NEXT" 0.67.0-2.rc)"
  SECOND_WRITE="$(releases__certified__write "$SECOND")"
  @get expected "$SECOND_WRITE" '.expected'
  assert_equal "$expected" "$certified_head"
  @get ADVANCE "$SECOND_WRITE" '.commit'
  @get SECOND_commit "$SECOND" '.commit'
  assert_equal "$(parents_of "$ADVANCE")" "$certified_head $SECOND_commit"
  @get first "$SECOND" '.commit'
  assert_equal "$(git_w rev-parse "$ADVANCE^{tree}")" "$(git_w rev-parse "$first^{tree}")"

  @arr list "$SECOND_WRITE"
  run releases__record__publish origin "$SECOND" "$list"
  assert_output "true"
  assert_equal "$(origin_certified)" "$ADVANCE"
  @get first "$SECOND" '.commit'
  assert_equal "$(git -C "$WORK" ls-remote origin 'refs/tags/0.67.0-2.rc^{}' | cut -f1)" "$first"
}

@test "releases__certified__write: a record whose candidate is not on the trunk is refused, and certified does not move" {
  echo local >> "$WORK/file"
  git_w add file
  git_w commit -q -m "not landed"
  UNLANDED="$(git_w rev-parse HEAD)"
  RECORD="$(releases__record__write "$UNLANDED" 0.67.0-1.rc)"

  run releases__certified__write "$RECORD"
  assert_failure
  assert_output --partial "is not on the trunk"
  assert_equal "$(origin_certified)" ""
}

@test "releases__certified__write: a record differing from its candidate outside the version files is refused" {
  git_w checkout -q --detach "$CANDIDATE"
  echo smuggled >> "$WORK/file"
  releases__record__set_latest 0.67.0-1.rc "$WORK"
  git_w add file .ops/lock
  git_w commit -q -m "$(releases__record__message 0.67.0-1.rc)"
  FORGED="$(git_w rev-parse HEAD)"
  git_w checkout -q main
  @obj RECORD '.name' 0.67.0-1.rc '.candidate' "$CANDIDATE" '.commit' "$FORGED"

  run releases__certified__write "$RECORD"
  assert_failure
  assert_output --partial "outside the version files"
  assert_equal "$(origin_certified)" ""
}

@test "releases__certified__write: a push whose certified has moved since the read is refused whole, tag included" {
  FIRST="$(releases__record__write "$CANDIDATE" 0.67.0-1.rc)"
  FIRST_WRITE="$(releases__certified__write "$FIRST")"
  # Another attempt advances certified between this one's read and its push.
  @get commit "$FIRST_WRITE" '.commit'
  git -C "$WORK" push -q origin "$commit:refs/heads/certified"
  MOVED="$(origin_certified)"
  git_w tag -d 0.67.0-1.rc >/dev/null
  SECOND="$(GIT_COMMITTER_DATE=2026-01-01T00:00:00Z releases__record__write "$CANDIDATE" 0.67.0-1.rc)"
  @get SECOND_commit "$SECOND" '.commit'
  @set STALE_WRITE "$FIRST_WRITE" '.commit' "$(git__commits__graft "$SECOND_commit" "certified: 0.67.0-1.rc" "$SECOND_commit")"

  @arr list "$STALE_WRITE"
  run releases__record__publish origin "$SECOND" "$list"
  assert_output "false"
  assert_equal "$(origin_certified)" "$MOVED"
  assert_equal "$(git -C "$WORK" ls-remote origin 'refs/tags/0.67.0-1.rc' | wc -l)" "0"
}
