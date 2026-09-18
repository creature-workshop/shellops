#!/usr/bin/env bats
# Covers actions/git/sign: a key given turns signing on for commits and tags
# through a file only this user can read; no key signs nothing and says so.

setup() {
  load helpers/setup.bash

  # The repository under test, read with no global or system config behind
  # it, so the developer's own signing setup cannot answer for the action.
  export GIT_CONFIG_GLOBAL=/dev/null
  export GIT_CONFIG_SYSTEM=/dev/null
  REPO="$BATS_TEST_TMPDIR/repo"
  git init -q "$REPO"
  cd "$REPO" || return 1
}

@test "git sign: a key turns on ssh signing for commits and tags, from a private file" {
  run "$SHELLOPS_DIR/actions/git/sign" "ssh-ed25519 AAAA test-key"
  assert_success

  assert_equal "$(git config --local gpg.format)" "ssh"
  assert_equal "$(git config --local commit.gpgsign)" "true"
  assert_equal "$(git config --local tag.gpgsign)" "true"

  local key_file
  key_file="$(git config --local user.signingkey)"
  assert_equal "$(cat "$key_file")" "ssh-ed25519 AAAA test-key"
  assert_equal "$(stat -c %a "$key_file")" "600"
}

@test "git sign: no key signs nothing, says so, and leaves the config alone" {
  run "$SHELLOPS_DIR/actions/git/sign" ""
  assert_success
  assert_output --partial "stay unsigned"

  run git config --local commit.gpgsign
  assert_failure
}
