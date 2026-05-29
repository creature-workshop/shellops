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
# actions/git/auth -- HTTPS token-in-URL auth (forge-agnostic)
# ======================================================================

@test "auth: injects credentials into a clean HTTPS origin" {
  git -C "$REPO_DIR" remote set-url origin "https://forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://blizz:tok123@forge.example.com/org/repo.git"
}

@test "auth: replaces pre-existing embedded credentials (no double creds)" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:oldjobtoken@forge.example.com/org/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://blizz:tok123@forge.example.com/org/repo.git"
  refute_output --partial "gitlab-ci-token"
  refute_output --partial "oldjobtoken"
}

@test "auth: preserves a nested subgroup path" {
  git -C "$REPO_DIR" remote set-url origin \
    "https://gitlab-ci-token:job@forge.example.com/group/sub/repo.git"

  run env -C "$REPO_DIR" bash "$SHELLOPS_DIR/actions/git/auth" "blizz" "tok123"
  assert_success

  run git -C "$REPO_DIR" remote get-url origin
  assert_output "https://blizz:tok123@forge.example.com/group/sub/repo.git"
}
