#!/usr/bin/env bats
# Covers .scripts/staging-siblings, which points every tree a lock pins at
# its staging copy on github.com for the staging copy's own workflow, and
# the workflow step that runs it on the private copy alone.

setup() {
  load helpers/json_setup.bash
  LOCK="$BATS_TEST_TMPDIR/lock"
  write_lock '{"dependencies":{"imports":{"strata":{"commit":"a"},"shell-logs":{"commit":"b","via":"strata"}},"tools":{"git":{"shell-lint":{"version":"c"},"shell-logs":{"version":"b"}}}}}'
}

# Writes the lock $1 as the lock is kept, one member per line, which is how the boot reads it.
write_lock() {
  @dump __write_lock__text "$1"
  printf '%s\n' "$__write_lock__text" > "$LOCK"
}

@test "staging-siblings: one <NAME>_URL per tree the lock pins, each at its -staging copy under the owner, a name pinned twice once" {
  run "$SHELLOPS_DIR/.scripts/staging-siblings" creature-workshop "$LOCK"
  assert_success
  assert_output "SHELL_LINT_URL=https://github.com/creature-workshop/shell-lint-staging.git
SHELL_LOGS_URL=https://github.com/creature-workshop/shell-logs-staging.git
STRATA_URL=https://github.com/creature-workshop/strata-staging.git"
}

@test "staging-siblings: a lock pinning no tree prints nothing" {
  write_lock '{"dependencies":{}}'
  run "$SHELLOPS_DIR/.scripts/staging-siblings" creature-workshop "$LOCK"
  assert_success
  assert_output ""
}

@test "staging-siblings: without an owner it fails with the usage" {
  run "$SHELLOPS_DIR/.scripts/staging-siblings"
  assert_failure
  assert_output --partial "the owner is required"
}

@test "site.yml: every job of the GitHub site names the staging siblings on the private copy before its first shellops command" {
  run grep -c -- 'uses: actions/checkout@v4' "$SHELLOPS_DIR/.github/workflows/site.yml"
  checkouts="$output"
  # shellcheck disable=SC2016  # the $-expressions are the workflow's, matched as text
  run grep -c -- 'run: .scripts/staging-siblings "${{ github.repository_owner }}" >> "$GITHUB_ENV"' "$SHELLOPS_DIR/.github/workflows/site.yml"
  assert_output "$checkouts"
  run grep -c -- 'if: github.event.repository.private' "$SHELLOPS_DIR/.github/workflows/site.yml"
  assert_output "$checkouts"
}
