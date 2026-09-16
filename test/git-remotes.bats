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
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
  echo a > "$WORK/a"; git_w add a; git_w commit -q -m "A: add a"
  git_w tag -a -m 1.0.0 1.0.0
}

remote_tag() {
  git -C "$REMOTE" rev-parse --verify --quiet "refs/tags/$1^{commit}"
}

@test "git_remote_set: adds a remote the clone lacks" {
  run git_remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git_remote_set: moves a remote the clone has" {
  git_w remote add elsewhere /nowhere

  run git_remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git_authorize_host: sets basic credentials for the host in a header, on the repository's own config" {
  run git_authorize_host https://gitlab.com oauth2 secret
  assert_success
  assert_equal "$(git_w config --get http.https://gitlab.com/.extraheader)" "Authorization: Basic $(printf 'oauth2:secret' | base64)"
  assert_equal "$(git_w config --get-regexp 'remote\..*\.url' | grep -c secret || true)" "0"
}

@test "git_push_tag: pushes a tag the remote lacks" {
  git_remote_set elsewhere "$REMOTE"

  run git_push_tag elsewhere 1.0.0
  assert_success
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse '1.0.0^{commit}')"
}

@test "git_push_tag: a tag the remote holds at the same commit is nothing to do" {
  git_remote_set elsewhere "$REMOTE"
  git_push_tag elsewhere 1.0.0

  run git_push_tag elsewhere 1.0.0
  assert_success
}

@test "git_push_tag: a tag the remote holds at another commit is refused" {
  git_remote_set elsewhere "$REMOTE"
  git_push_tag elsewhere 1.0.0
  git_w tag -d 1.0.0
  git_w tag -a -m again 1.0.0 HEAD~1

  run git_push_tag elsewhere 1.0.0
  assert_failure
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse 'HEAD^{commit}')"
}
