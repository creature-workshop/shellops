#!/usr/bin/env bats
# Covers lib/git/tags.sh: the tags a repository holds, the ones on a commit,
# the annotated tag put on one,
# whether a branch reaches one, and dropping one here and on a remote.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/tags.sh"

  TMPROOT="$(mktemp -d)"
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"
  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  git_w commit -q --allow-empty -m seed
  git_w tag seed
  git_w commit -q --allow-empty -m next
  git_w remote add origin "$ORIGIN"
  git_w push -q -u origin main --tags
  export PROJ="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c commit.gpgSign=false -c tag.gpgSign=false "$@"
}

# Leaves a tag on a commit no branch reaches: the shape a force-push leaves.
tag_dropped_commit() {
  git_w checkout -q --detach main
  git_w commit -q --allow-empty -m dropped
  git_w tag "$1"
  git_w checkout -q main
}

@test "git__tags: every tag the repository holds, the empty array for none" {
  git_w tag other
  assert_equal "$(json_of "$(git__tags)")" '["other","seed"]'

  git_w tag -d seed other >/dev/null
  assert_equal "$(json_of "$(git__tags)")" '[]'
}

@test "git__tags_at: the tags on the commit itself, the empty array for an untagged one, non-zero for no commit" {
  git_w tag also main~1
  assert_equal "$(json_of "$(git__tags_at main~1)")" '["also","seed"]'
  assert_equal "$(json_of "$(git__tags_at main)")" '[]'

  run git__tags_at nothing
  assert_failure
}

@test "git__branches_containing: the local and remote-tracking branches that hold the commit" {
  git_w branch side main~1
  assert_equal "$(json_of "$(git__branches_containing seed)")" '["main","side","origin/main"]'

  tag_dropped_commit stray
  assert_equal "$(json_of "$(git__branches_containing stray)")" '[]'
}

@test "git__tag_reached: true when some branch holds the tag's commit, false for a dropped one" {
  assert_equal "$(git__tag_reached seed)" true

  tag_dropped_commit stray
  assert_equal "$(git__tag_reached stray)" false
}

@test "git__tag_reached: a listing many branches long is still read as reached" {
  for i in $(seq 1 60); do
    git_w branch "side-$i" main~1
  done

  assert_equal "$(git__tag_reached seed)" true
}

@test "git__tag_delete: drops the tag here and leaves the remote's, and a missing tag is nothing to do" {
  run git__tag_delete seed
  assert_success
  assert_equal "$(git_w tag -l seed)" ""
  assert_equal "$(git -C "$ORIGIN" tag -l seed)" "seed"

  run git__tag_delete seed
  assert_success
}

@test "git__tag_delete_remote: drops the tag on the remote and leaves this clone's" {
  run git__tag_delete_remote origin seed
  assert_success
  assert_equal "$(git -C "$ORIGIN" tag -l seed)" ""
  assert_equal "$(git_w tag -l seed)" "seed"
}

@test "git__tag_annotate: an annotated tag on HEAD, or on the commit named, and a refusal for a name already held" {
  git_w config tag.gpgSign false
  git_w config user.email t@t
  git_w config user.name t

  run git__tag_annotate 1.2.0-1.dev
  assert_success
  assert_equal "$(git_w cat-file -t 1.2.0-1.dev)" tag
  assert_equal "$(git_w rev-parse '1.2.0-1.dev^{}')" "$(git_w rev-parse main)"

  run git__tag_annotate 1.2.0-2.dev main~1
  assert_success
  assert_equal "$(git_w rev-parse '1.2.0-2.dev^{}')" "$(git_w rev-parse main~1)"

  run git__tag_annotate 1.2.0-1.dev
  assert_failure
}
