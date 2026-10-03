#!/usr/bin/env bats
# lib/self/resolve: self__resolve__git reads imports.yaml and the git
# channel of tools.yaml, fetches each tree, walks a run-time dependency
# through its lock when it has one and through the submodules it pins
# otherwise, leaving a vendored shellops out, does not walk a dev-time
# one, and refuses a repository reached at two commits or an entry with
# no commit, naming them.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/fixtures.sh"
  import "$SHELLOPS_DIR/lib/self/resolve.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  STRATA="$(git__trees__fixture_strata_forge "$FORGE")"
  LOGS="$(git -C "$FORGE/shell-logs.git" rev-parse main)"
  TOOL="$(self__fixture_locked_forge "$FORGE")"
  HELPER="$(git -C "$FORGE/helper.git" rev-parse main)"
  HOST="$BATS_TEST_TMPDIR/host"
  git__trees__fixture_host "$HOST" "$FORGE"
  mkdir -p "$HOST/.ops/config"
  export PROJ="$HOST"
  unset STRATA_URL SHELL_LOGS_URL TOOL_URL HELPER_URL
}

declare_imports() {
  printf '%s\n' "$@" > "$HOST/.ops/config/imports.yaml"
}

declare_tools_git() {
  printf 'git:\n%s\n' "$(printf '  %s\n' "$@")" > "$HOST/.ops/config/tools.yaml"
}

@test "self__resolve__git: a run-time dependency without a lock contributes the submodules it pins, named by its .gitmodules, except a vendored shellops" {
  declare_imports "strata:" "  commit: $STRATA"

  run self__resolve__git
  assert_success
  assert_equal "$(@get "$output" '.strata.commit')" "$STRATA"
  assert_equal "$(@get "$output" '.strata.scope')" "run-time"
  assert_equal "$(@get "$output" '.strata.repository' none)" "none"
  assert_equal "$(@get "$output" '."shell-logs".commit')" "$LOGS"
  assert_equal "$(@get "$output" '."shell-logs".via')" "strata"
  assert_equal "$(@get "$output" '."shell-logs".mount')" "shell/.logs"
  assert_equal "$(@get "$output" '."shell-logs".repository')" "../shell-logs.git"
  assert_equal "$(@get "$output" '.shellops' none)" "none"
  assert_equal "$(@len "$output")" 2
  assert [ -f "$HOST/.ops/cache/strata/$STRATA/shell/silt/api.sh" ]
  assert [ -f "$HOST/.ops/cache/shell-logs/$LOGS/shell/log/api.sh" ]
}

@test "self__resolve__git: a run-time dependency with a lock contributes the run-time entries of its lock and not the dev-time ones" {
  declare_imports "tool:" "  commit: $TOOL"

  run self__resolve__git
  assert_success
  assert_equal "$(@get "$output" '.tool.commit')" "$TOOL"
  assert_equal "$(@get "$output" '.helper.commit')" "$HELPER"
  assert_equal "$(@get "$output" '.helper.via')" "tool"
  assert_equal "$(@get "$output" '.helper.mount' none)" "none"
  assert_equal "$(@get "$output" '.shellops' none)" "none"
  assert_equal "$(@len "$output")" 2
}

@test "self__resolve__git: a dev-time tree of the git channel is fetched and not walked, and a declared repository is kept" {
  declare_tools_git "strata:" "  version: $STRATA" "  repository: ../strata.git"

  run self__resolve__git
  assert_success
  assert_equal "$(@get "$output" '.strata.scope')" "dev-time"
  assert_equal "$(@get "$output" '.strata.repository')" "../strata.git"
  assert_equal "$(@len "$output")" 1
  assert [ -f "$HOST/.ops/cache/strata/$STRATA/shell/silt/api.sh" ]
}

@test "self__resolve__git: a repository reached at the same commit twice is one entry, and at two commits is refused naming both paths" {
  declare_imports "strata:" "  commit: $STRATA" "shell-logs:" "  commit: $LOGS"
  run self__resolve__git
  assert_success
  assert_equal "$(@len "$output")" 2

  mkdir -p "$FORGE/again"
  __other="$(git__trees__fixture_published "$FORGE/again/shell-logs.git" shell/log/api.sh '# another logger')"
  declare_imports "strata:" "  commit: $STRATA" "shell-logs:" "  commit: $__other" "  repository: $FORGE/again/shell-logs.git"
  run self__resolve__git
  assert_failure
  assert_output --partial "shell-logs is pinned at two commits: $__other by shell-logs and $LOGS by strata > shell-logs"
}

@test "self__resolve__git: an entry with no commit is refused, a tree that cannot be fetched fails naming it, and no declaration resolves to nothing" {
  declare_imports "strata: {}"
  run self__resolve__git
  assert_failure
  assert_output --partial "strata names no commit"

  declare_imports "strata:" "  commit: 0000000000000000000000000000000000000abc"
  run self__resolve__git
  assert_failure
  assert_output --partial "strata at 0000000000000000000000000000000000000abc could not be fetched"

  rm "$HOST/.ops/config/imports.yaml"
  run self__resolve__git
  assert_success
  assert_output "$(@obj)"
}

@test "self__resolve__git: walks a dependency's gitlinks for a caller with IFS unset under set -u" {
  declare_imports "strata:" "  commit: $STRATA"

  run bash -uc 'unset IFS; source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/self/resolve.sh"; self__resolve__git'
  assert_success
  assert_equal "$(@get "$output" '.strata.commit')" "$STRATA"
  assert_equal "$(@get "$output" '."shell-logs".via')" "strata"
}
