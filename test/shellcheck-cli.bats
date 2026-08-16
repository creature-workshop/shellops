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

# ==========================================================================
# discovery
# ==========================================================================

@test "discover_files: skips git-ignored directories" {
  __repo="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$__repo/cli" "$__repo/junk"
  git -C "$__repo" init -q
  git -C "$__repo" config user.email t@example.com
  git -C "$__repo" config user.name tester
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/cli/ok"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/junk/stale"
  printf 'junk/\n' > "$__repo/.gitignore"
  printf '%s\n' '{"include":[],"exclude":[]}' > "$__repo/shellcheck.json"
  git -C "$__repo" add cli/ok .gitignore shellcheck.json
  git -C "$__repo" commit -qm init

  CONFIG="$__repo/shellcheck.json"
  PROJ="$__repo" run discover_files
  assert_success
  assert_output --partial "/cli/ok"
  refute_output --partial "junk"
}

@test "select_named: an explicit untracked shell file is still kept" {
  __f="$BATS_RUN_TMPDIR/shellcheck-cli/$BATS_TEST_NUMBER/untracked.sh"
  mkdir -p "$(dirname "$__f")"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__f"

  CONFIG="$BATS_TEST_TMPDIR/shellcheck.json"
  printf '%s\n' '{"include":[],"exclude":[]}' > "$CONFIG"

  run select_named "$__f"
  assert_success
  assert_output --partial "untracked.sh"
}
