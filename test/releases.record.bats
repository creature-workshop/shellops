#!/usr/bin/env bats
# Covers lib/releases/record.sh: the record's fields in the lock, the trailer
# a record carries, the record a reader tells at a ref, and the record an
# attempt writes off a candidate and publishes with its tag.

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/git/fixtures.sh" \
    "$SHELLOPS_DIR/lib/releases/record.sh"

  TMPROOT="$(mktemp -d)"
  make_repo
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# main: a merge, then a record of 1.2.0-dev.7 on top of it.
make_repo() {
  WORK="$TMPROOT/work"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"
  releases__record__set latest 1.1.0 "$WORK"
  git_w add file .ops/lock
  git_w commit -q -m "merge: the work"
  MERGE="$(git_w rev-parse HEAD)"
  releases__record__set latest 1.2.0-dev.7 "$WORK"
  git_w add .ops/lock
  git_w commit -q -m "chore: release 1.2.0-dev.7 (!12)" -m "$(releases__record__trailer 1.2.0-dev.7)"
}

# A forge standing in: a bare origin whose main holds a candidate carrying the
# manifest fixture and a lock at 1.2.0-dev, and a clone of it the attempt works
# in, which the module reads as the project.
make_origin_repo() {
  ORIGIN="$(git__fixture_bare_remote "$TMPROOT/origin.git")"
  WORK="$(git__fixture_clone "$ORIGIN" "$TMPROOT/clone")"
  cp "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" "$WORK/manifest.json"
  releases__record__set latest 1.2.0-dev "$WORK"
  git_w add manifest.json .ops/lock
  git_w commit -q -m "merge: the candidate"
  git_w push -q origin main
  CANDIDATE="$(git_w rev-parse HEAD)"
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
  __manifest__API_CACHE="$(@obj)"
}

origin_tag_commit() {
  git -C "$WORK" ls-remote origin "refs/tags/$1^{}" | cut -f1
}

@test "releases__record__trailer: the trailer naming the version" {
  run releases__record__trailer 1.2.0-rc.1
  assert_output "Release-Record: 1.2.0-rc.1"
}

@test "releases__record__at: the version the record at the tip carries, and nothing for a merge" {
  assert_equal "$(releases__record__at main)" "1.2.0-dev.7"
  assert_equal "$(releases__record__at "$MERGE")" ""

  run releases__record__at nothing-here
  assert_failure
}

@test "releases__record__field: the field from the lock, else from a manifest.json that still carries it, and a refusal when neither does" {
  assert_equal "$(releases__record__field latest)" "1.2.0-dev.7"

  rm "$WORK/.ops/lock"
  jq '.latest = "0.9.0" | .stable = "0.8.0"' "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" > "$WORK/manifest.json"
  assert_equal "$(releases__record__field latest)" "0.9.0"
  assert_equal "$(releases__record__field stable)" "0.8.0"

  rm "$WORK/manifest.json"
  run releases__record__field latest
  assert_failure
}

@test "releases__record__from_lock: each field reads back from the lock's release section, beside what the lock already holds, and nothing reads from no lock" {
  EMPTY="$TMPROOT/empty"
  mkdir -p "$EMPTY"
  run releases__record__from_lock latest "$EMPTY"
  assert_success
  assert_output ""

  self__lock__set_seeds 42 43 "$EMPTY"
  releases__record__set latest 1.2.0-dev.3 "$EMPTY"
  releases__record__set stable 1.1.0 "$EMPTY"

  assert_equal "$(releases__record__from_lock latest "$EMPTY")" "1.2.0-dev.3"
  assert_equal "$(releases__record__from_lock stable "$EMPTY")" "1.1.0"
  assert_equal "$(self__lock__seed doc "$EMPTY")" "42"
}

@test "releases__record__set: writes the field to the lock, and the manifest.json beside it is left alone" {
  printf '{"latest":"0.9.0"}\n' > "$WORK/manifest.json"
  releases__record__set latest 1.3.0

  assert_equal "$(releases__record__from_lock latest "$WORK")" "1.3.0"
  assert_equal "$(releases__record__field latest)" "1.3.0"
  assert_equal "$(cat "$WORK/manifest.json")" '{"latest":"0.9.0"}'
}


@test "releases__record__message: the release subject, then the trailer" {
  run releases__record__message 1.2.0-1.rc
  assert_output "$(printf 'chore: release 1.2.0-1.rc\n\nRelease-Record: 1.2.0-1.rc')"
}

@test "releases__record__write: the record struct, its commit off the candidate differing in the version files alone, tagged, with the checkout untouched" {
  make_origin_repo

  REC="$(releases__record__write "$CANDIDATE" 1.2.0-1.rc)"
  assert_equal "$(@get "$REC" '.name')" "1.2.0-1.rc"
  assert_equal "$(@get "$REC" '.candidate')" "$CANDIDATE"
  RECORD="$(@get "$REC" '.commit')"
  [ -n "$RECORD" ]

  assert_equal "$(git_w rev-parse "$RECORD^")" "$CANDIDATE"
  assert_equal "$(git_w diff --name-only "$CANDIDATE" "$RECORD")" ".ops/lock"
  assert_equal "$(@get "$(git_w show "$RECORD:.ops/lock")" '.release.latest')" "1.2.0-1.rc"
  assert_equal "$(releases__record__at "$RECORD")" "1.2.0-1.rc"
  assert_equal "$(git_w rev-parse "1.2.0-1.rc^{commit}")" "$RECORD"

  assert_equal "$(git_w branch --show-current)" "main"
  assert_equal "$(git_w rev-parse HEAD)" "$CANDIDATE"
  assert_equal "$(git_w status --porcelain)" ""
  assert_equal "$(git_w worktree list | wc -l)" "1"
  assert_equal "$(git_w branch -a --contains "$RECORD")" ""
}

@test "releases__record__write: a name this clone already holds as a tag is refused, and no worktree is left behind" {
  make_origin_repo
  git_w tag 1.2.0-1.rc "$CANDIDATE"

  run releases__record__write "$CANDIDATE" 1.2.0-1.rc
  assert_failure
  assert_equal "$(git_w worktree list | wc -l)" "1"
  assert_equal "$(git_w rev-parse "1.2.0-1.rc^{commit}")" "$CANDIDATE"
}

@test "releases__record__publish: the tag reaches origin carrying the record, and a second record of the same name is refused with origin unchanged" {
  make_origin_repo
  FIRST="$(releases__record__write "$CANDIDATE" 1.2.0-1.rc)"

  run releases__record__publish origin "$FIRST"
  assert_success
  assert_output "true"
  assert_equal "$(origin_tag_commit 1.2.0-1.rc)" "$(@get "$FIRST" '.commit')"

  git_w tag -d 1.2.0-1.rc >/dev/null
  SECOND="$(GIT_COMMITTER_DATE=2026-01-01T00:00:00Z releases__record__write "$CANDIDATE" 1.2.0-1.rc)"
  assert_not_equal "$(@get "$SECOND" '.commit')" "$(@get "$FIRST" '.commit')"

  run releases__record__publish origin "$SECOND"
  assert_success
  assert_output "false"
  assert_equal "$(origin_tag_commit 1.2.0-1.rc)" "$(@get "$FIRST" '.commit')"
}
