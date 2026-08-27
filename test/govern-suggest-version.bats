#!/usr/bin/env bats
# Covers `action govern suggest-version`: the two short-circuits that are not
# errors, the planning failure that is, and the narrow staging that keeps a
# job's own leftovers out of the bot's commit.
#
# SC2016 is waived because stub bodies are single-quoted on purpose: their $1 /
# $PATH must reach the generated script literally, not expand as it is written.
# shellcheck disable=SC2317,SC2030,SC2031,SC2016

setup() {
  load helpers/setup.bash
  load helpers/exec_stub.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/govern/suggest-version"

  exec_stub_reset
}

# Build a bare "origin" and a working clone holding a seeded manifest.
make_repo_with_manifest() {
  ORIGIN="$BATS_TEST_TMPDIR/origin.git"
  WORK="$BATS_TEST_TMPDIR/work"

  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  git -C "$WORK" config user.name test
  git -C "$WORK" config user.email test@example.com
  echo '{"latest":"1.2.3"}' > "$WORK/manifest.json"
  git -C "$WORK" add manifest.json
  git -C "$WORK" commit -q -m "seed"
  git -C "$WORK" remote add origin "$ORIGIN"
  git -C "$WORK" push -q -u origin main
}

# ======================================================================
# main -- the cases that are not errors
# ======================================================================

@test "main: a review with no version-affecting labels plans nothing" {
  stub_exec cli/plan-version 'exit 0'
  stub_exec_forbidden cli/sync-manifest

  SHELLOPS_DIR="$EXEC_STUBS" ARG_BRANCH="review" run main

  assert_success
  assert_output --partial "nothing to plan"
}

@test "main: a manifest already recording the plan is left untouched" {
  stub_exec cli/plan-version 'echo 1.2.3'
  stub_exec_forbidden cli/sync-manifest
  manifest_get() { echo "1.2.3"; }

  SHELLOPS_DIR="$EXEC_STUBS" ARG_BRANCH="review" run main

  assert_success
  assert_output --partial "already records the planned version (1.2.3)"
}

# ======================================================================
# main -- the case that is an error
# ======================================================================

@test "main: a planning failure is surfaced, not swallowed" {
  stub_exec cli/plan-version 'echo "contradictory channel labels" >&2; exit 1'
  stub_exec_forbidden cli/sync-manifest

  SHELLOPS_DIR="$EXEC_STUBS" ARG_BRANCH="review" run main

  assert_failure
}

@test "main: a missing push target fails before the manifest is written" {
  stub_exec cli/plan-version 'echo 1.3.0'
  stub_exec_forbidden cli/sync-manifest
  manifest_get() { echo "1.2.3"; }

  SHELLOPS_DIR="$EXEC_STUBS" ARG_BRANCH="" run main

  assert_failure
  assert_output --partial "no branch to push to"
}

# ======================================================================
# main -- the happy path
# ======================================================================

@test "main: a new plan is recorded and pushed to the review's branch" {
  make_repo_with_manifest
  cd "$WORK"

  stub_exec cli/plan-version 'echo 1.3.0'
  stub_exec cli/sync-manifest \
    'tmp=$(mktemp); jq --arg v "$1" ".latest=\$v" manifest.json > "$tmp"; mv "$tmp" manifest.json'
  # Mirrors the real contract: -m <msg> -- <path>...
  stub_exec cli/git-commit 'msg="$2"; shift 3; git add -- "$@"; git commit -q -m "$msg"'
  manifest_get() { echo "1.2.3"; }

  SHELLOPS_DIR="$EXEC_STUBS" ARG_BRANCH="main" run main

  assert_success
  assert_output --partial "Planning 1.2.3 -> 1.3.0"

  run jq -r .latest manifest.json
  assert_output "1.3.0"

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "chore: plan version 1.3.0 [skip ci]"
}

# ======================================================================
# commit_and_push -- staging narrowness
# ======================================================================

# ======================================================================
# assert_push_target
# ======================================================================

@test "assert_push_target: fails when no branch is known" {
  ARG_BRANCH="" run assert_push_target

  assert_failure
  assert_output --partial "no branch to push to"
}

@test "assert_push_target: passes when a branch is set" {
  ARG_BRANCH="review" run assert_push_target

  assert_success
}

# ======================================================================
# parse_args
# ======================================================================

@test "parse_args: a positional argument overrides the CI default" {
  ARG_BRANCH="from-ci"

  parse_args "explicit-branch"

  [ "$ARG_BRANCH" = "explicit-branch" ]
}

@test "parse_args: no argument leaves the CI default in place" {
  ARG_BRANCH="from-ci"

  parse_args

  [ "$ARG_BRANCH" = "from-ci" ]
}

@test "parse_args: an unknown flag is rejected" {
  run parse_args --nope

  assert_failure
  assert_output --partial "Unknown option: --nope"
}

@test "parse_args: --help prints the usage and exits 0" {
  run parse_args --help

  assert_success
  assert_output --partial "action govern suggest-version"
}

@test "commit_and_push: stages manifest.json alone, not the job's leftovers" {
  make_repo_with_manifest
  cd "$WORK"

  # What `ops install` leaves behind mid-job, and what `git add -A` would sweep.
  mkdir -p .opcache
  echo 'export PATH="/root/.cargo/bin:$PATH"' > .opcache/env.sh
  echo '{"latest":"1.3.0"}' > manifest.json

  # Deliberately the real cli/git-commit, not a stub: the guarantee under test is
  # that its pathspec keeps the artifact out of the commit, which a stub would
  # only restate.
  ARG_BRANCH="main" run commit_and_push 1.3.0

  assert_success

  run git show --name-only --format= HEAD
  assert_output "manifest.json"

  run git status --porcelain --untracked-files=all .opcache/env.sh
  assert_output "?? .opcache/env.sh"
}
