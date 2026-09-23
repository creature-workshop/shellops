#!/usr/bin/env bats
# Covers lib/git/remotes.sh: a remote named for a repository elsewhere, added
# or moved; a host authorized with a bot's credentials in a header and never
# in a URL; and a tag pushed to a remote, which is quiet when the remote holds
# it at the same commit and refused when it holds it at another; each against
# a bare remote.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/remotes.sh"

  TMPROOT="$(mktemp -d)"
  make_remote_and_clone
  export PROJ="$WORK"
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A bare remote, and a clone whose main holds seed and A, tagged 1.0.0 at A.
make_remote_and_clone() {
  REMOTE="$TMPROOT/elsewhere.git"
  WORK="$TMPROOT/work"

  git init -q --bare -b main "$REMOTE"
  git init -q -b main "$WORK"
  # git__publish_empty_commit commits in the clone with git's own identity, so
  # the clone names one rather than relying on the host's gitconfig.
  git -C "$WORK" config user.email t@t
  git -C "$WORK" config user.name t
  git -C "$WORK" config commit.gpgSign false
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
  echo a > "$WORK/a"; git_w add a; git_w commit -q -m "A: add a"
  git_w tag -a -m 1.0.0 1.0.0
}

remote_tag() {
  git -C "$REMOTE" rev-parse --verify --quiet "refs/tags/$1^{commit}"
}

@test "git__remote_set: adds a remote the clone lacks" {
  run git__remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git__remote_set: moves a remote the clone has" {
  git_w remote add elsewhere /nowhere

  run git__remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git__authorize_host: sets basic credentials for the host in a header, on the repository's own config" {
  run git__authorize_host https://gitlab.com oauth2 secret
  assert_success
  assert_equal "$(git_w config --get http.https://gitlab.com/.extraheader)" "Authorization: Basic $(printf 'oauth2:secret' | base64)"
  assert_equal "$(git_w config --get-regexp 'remote\..*\.url' | grep -c secret || true)" "0"
}

@test "git__push_tag: pushes a tag the remote lacks" {
  git__remote_set elsewhere "$REMOTE"

  run git__push_tag elsewhere 1.0.0
  assert_success
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse '1.0.0^{commit}')"
}

@test "git__push_tag: a tag the remote holds at the same commit is nothing to do" {
  git__remote_set elsewhere "$REMOTE"
  git__push_tag elsewhere 1.0.0

  run git__push_tag elsewhere 1.0.0
  assert_success
}

@test "git__push_tag: a tag the remote holds at another commit is refused" {
  git__remote_set elsewhere "$REMOTE"
  git__push_tag elsewhere 1.0.0
  git_w tag -d 1.0.0
  git_w tag -a -m again 1.0.0 HEAD~1

  run git__push_tag elsewhere 1.0.0
  assert_failure
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse 'HEAD^{commit}')"
}

@test "git__publish_empty_commit: publishes a branch of one empty commit on top of the ref, leaving the checkout alone" {
  git__remote_set elsewhere "$REMOTE"
  local before
  before="$(git_w rev-parse HEAD)"

  run git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1"
  assert_success

  local published
  published="$(git -C "$REMOTE" rev-parse refs/heads/promote/1.1.0-rc.1)"
  assert_equal "$published" "$output"
  assert_equal "$(git -C "$REMOTE" rev-parse "$published^")" "$before"
  assert_equal "$(git -C "$REMOTE" rev-parse "$published^{tree}")" "$(git_w rev-parse 'main^{tree}')"
  assert_equal "$(git -C "$REMOTE" log -1 --format=%s "$published")" "promote: 1.1.0-rc.1"
  assert_equal "$(git_w rev-parse HEAD)" "$before"
  assert_equal "$(git_w rev-parse --abbrev-ref HEAD)" "main"
}

@test "git__publish_empty_commit: a branch the remote holds elsewhere is refused, never forced" {
  git__remote_set elsewhere "$REMOTE"
  local first
  first="$(git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1")"

  run git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1, again"
  assert_failure
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/promote/1.1.0-rc.1)" "$first"
}
