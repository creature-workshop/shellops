#!/usr/bin/env bats
# Covers cli/git-commit's staging modes: the pathspec tail, --all, and the
# already-staged default, plus the no-op and the refusal to mix the first two.
#
# Each test runs in a throwaway repo seeded with a tracked file and an untracked
# artifact, because the distinction that matters is whether a mode sweeps that
# artifact into the commit.

setup() {
  load helpers/setup.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/cli/git-commit"

  TMPROOT="$(mktemp -d)"
  make_repo
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

# A repo with two tracked files, both dirty, plus an untracked build artifact.
make_repo() {
  WORK="$TMPROOT/work"

  git init -q -b main "$WORK"
  git -C "$WORK" config user.name test
  git -C "$WORK" config user.email test@example.com
  echo 'original' > "$WORK/manifest.json"
  echo 'original' > "$WORK/other.json"
  git -C "$WORK" add manifest.json other.json
  git -C "$WORK" commit -q -m "seed"

  echo 'changed' > "$WORK/manifest.json"
  echo 'changed' > "$WORK/other.json"
  mkdir -p "$WORK/.ops/cache"
  echo 'export PATH=/root/.cargo/bin' > "$WORK/.ops/cache/env.sh"
}

# The paths in the HEAD commit, newline-separated.
committed_paths() {
  git show --name-only --format= HEAD
}

@test "main: a pathspec commits only that path, leaving artifacts untracked" {
  run main -m "chore: plan version 1.2.3" -- manifest.json

  assert_success

  run committed_paths
  assert_output "manifest.json"

  # The artifact is still untracked, not merely uncommitted.
  run git status --porcelain --untracked-files=all .ops/cache/env.sh
  assert_output "?? .ops/cache/env.sh"
}

@test "main: a pathspec leaves a file the caller staged first out of the commit" {
  git add other.json

  run main -m "chore: plan version 1.2.3" -- manifest.json

  assert_success

  run committed_paths
  assert_output "manifest.json"

  # Still staged, and still uncommitted: the caller keeps its own work.
  run git diff --cached --name-only
  assert_output "other.json"
}

@test "main: a pathspec with nothing to say is a no-op even on a dirty index" {
  git checkout -- manifest.json
  git add other.json

  run main -m "chore: nothing" -- manifest.json

  assert_success
  assert_output --partial "Nothing to commit"

  run git log --oneline
  refute_output --partial "nothing"
}

@test "main: several pathspecs are all staged" {
  run main -m "chore: two files" -- manifest.json other.json

  assert_success

  run committed_paths
  assert_output "manifest.json
other.json"
}

@test "main: a pathspec containing a space survives argv rebuilding" {
  echo 'original' > "with space.json"
  git add "with space.json"
  git commit -q -m "add spaced file"
  echo 'changed' > "with space.json"

  run main -m "chore: spaced" -- "with space.json"

  assert_success

  run committed_paths
  assert_output "with space.json"
}

@test "main: a nonexistent pathspec fails without committing" {
  run main -m "chore: nope" -- does-not-exist.json

  assert_failure

  run git log --oneline
  assert_output --partial "seed"
  refute_output --partial "nope"
}

@test "main: --all still sweeps untracked artifacts in, as it always has" {
  run main --all -m "chore: everything"

  assert_success

  # Unchanged behavior, and precisely why a pathspec is worth having.
  run committed_paths
  assert_output --partial ".ops/cache/env.sh"
  assert_output --partial "manifest.json"
}

@test "main: --all and a pathspec together are refused" {
  run main --all -m "chore: both" -- manifest.json

  assert_failure
  assert_output --partial "mutually exclusive"

  run git log --oneline
  refute_output --partial "both"
}

@test "main: with no pathspec and no --all, whatever is staged is committed" {
  git add manifest.json

  run main -m "chore: pre-staged"

  assert_success

  run committed_paths
  assert_output "manifest.json"
}

@test "main: an empty index is a clean no-op" {
  git checkout -- manifest.json other.json

  run main -m "chore: nothing"

  assert_success
  assert_output --partial "Nothing to commit"

  run git log --oneline
  refute_output --partial "nothing"
}

@test "main: the message flag is used for the commit subject" {
  run main -m "chore: plan version 9.9.9 [skip ci]" -- manifest.json

  assert_success

  run git log -1 --format=%s
  assert_output "chore: plan version 9.9.9 [skip ci]"
}
