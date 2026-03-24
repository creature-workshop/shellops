#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/shellcheck"
}

# ==========================================================================
# require_shellcheck
# ==========================================================================

@test "require_shellcheck: passes when shellcheck is on PATH" {
  command -v shellcheck &>/dev/null || skip "shellcheck not installed"

  run require_shellcheck
  assert_success
}

@test "require_shellcheck: fails with install hint when shellcheck is missing" {
  local saved_path="$PATH"
  PATH="$(mktemp -d)"

  run require_shellcheck

  PATH="$saved_path"
  assert_failure
  assert_output --partial "shellcheck is not installed"
  assert_output --partial "ops install shellcheck"
}
