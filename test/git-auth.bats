#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash

  REPO_DIR="$(mktemp -d)"

  git -C "$REPO_DIR" init -q
  git -C "$REPO_DIR" -c user.name=test -c user.email=test@test commit --allow-empty -m "init" -q
  git -C "$REPO_DIR" remote add origin "https://placeholder.example.com/org/repo.git"
}

teardown() {
  rm -rf "$REPO_DIR"
}

# ======================================================================
# actions/git/auth -- HTTPS Authorization-extraheader auth (forge-agnostic)
#
# Credentials are attached as a server-scoped HTTP Basic extraheader, never
# embedded in the remote URL, so the token can't leak via `git remote -v`.
# ======================================================================

@test "auth: attaches a Basic extraheader and leaves the origin URL clean" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://forge.example.com/org/repo.git"

  run git -C "$REPO_DIR" config --get "http.https://forge.example.com/.extraheader"
  assert_output "Authorization: Basic $(printf '%s' 'blizz:tok123' | base64 | tr -d '\n')"
}

@test "auth: token never appears in the remote URL" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  refute_output --partial "tok123"
  refute_output --partial "blizz:"
}

@test "auth: strips pre-existing embedded credentials from the URL" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:oldjobtoken@forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://forge.example.com/org/repo.git"
  refute_output --partial "gitlab-ci-token"
  refute_output --partial "oldjobtoken"
}

@test "auth: preserves a nested subgroup path" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:job@forge.example.com/group/sub/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://forge.example.com/group/sub/repo.git"
}
