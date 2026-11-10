#!/usr/bin/env bats
# The opt-in --push mode: target guard before any write, the commit lands on
# the review's branch, and the pathspec stages the synced set alone -- every
# manifest the sync wrote, and nothing the job left behind.
# shellcheck disable=SC2317,SC2030,SC2031,SC2034,SC2016

setup() {
  load helpers/cargo_sync_version.bash
  cargo_sync_version_setup
}

@test "--push without a target fails before the crate is written" {
  forbid_writes
  ARG_BRANCH=""

  run main --push --from-manifest

  assert_failure
  assert_output --partial "no branch to push to"
}

@test "bare --push commits the synced crate to the review's branch" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  ARG_BRANCH="main"

  run main 1.3.0 --push

  assert_success

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "chore: sync crate version [skip ci]"
}

@test "--push takes the branch that follows it over the CI default" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  git checkout -q -b review
  ARG_BRANCH="from-ci"

  run main --workspace true --push review 1.3.0

  assert_success

  run git -C "$ORIGIN" log -1 --format=%s review
  assert_output "chore: sync crate version [skip ci]"
}

@test "--push reads a version after it as the version, not the branch" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  ARG_BRANCH="main"

  run main --push 1.3.0

  assert_success

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "chore: sync crate version [skip ci]"
}

@test "--push commits a nested crate's own lockfile, not the project root's" {
  make_repo_with_crate engine
  cd "$WORK"
  stub_cargo_writer
  ARG_BRANCH="main"

  run main --push --workspace --cargo-path engine/Cargo.toml 1.3.0

  assert_success

  run git show --name-only --format= HEAD
  assert_line "engine/Cargo.toml"
  assert_line "engine/Cargo.lock"
  refute_line "Cargo.toml"
  refute_line "Cargo.lock"
}

@test "--push stages the crate files alone, not the job's leftovers" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  ARG_BRANCH="main"

  # What `ops install` leaves behind mid-job, and what `git add -A` would sweep.
  mkdir -p .ops/cache
  echo 'export PATH="/root/.cargo/bin:$PATH"' > .ops/cache/env.sh

  run main --push 1.3.0

  assert_success

  run git status --porcelain --untracked-files=all .ops/cache/env.sh
  assert_output "?? .ops/cache/env.sh"
}

@test "--push pushes nothing when the manifest records no version" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  releases__record__get_latest() { echo ""; }
  ARG_BRANCH="main"

  run main --push --from-manifest

  assert_success

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "seed"
}

@test "--push commits every manifest a workspace sync writes" {
  make_repo_with_crate .
  cd "$WORK"
  stub_cargo_writer
  cargo__fixture_crate_files member
  git add member
  git commit -qm "member crate"
  cargo__set_workspace_version() {
    cargo__fixture_write_version "$1" "Cargo.toml"
    cargo__fixture_write_version "$1" "member/Cargo.toml"
  }
  cargo__workspace_sync_manifests() { @arr __cargo__workspace_sync_manifests__out "Cargo.toml" "member/Cargo.toml"; println "$__cargo__workspace_sync_manifests__out"; }
  ARG_BRANCH="main"

  run main --workspace true --push 1.3.0

  assert_success

  run git show --name-only --format= HEAD
  assert_line "Cargo.toml"
  assert_line "member/Cargo.toml"
  assert_line "Cargo.lock"
}
