#!/usr/bin/env bats
# lib/self/resolve: self__resolve__imports reads imports.yaml, fetches
# each tree, walks a dependency through the imports its lock records when
# it records any and through the submodules it pins otherwise, leaving a
# vendored shellops out, leaves the git channel of tools.yaml to the toolchain, and refuses
# a repository reached at two commits or an entry with no commit, naming
# them.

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

@test "self__resolve__imports: a run-time dependency without a lock contributes the submodules it pins, named by its .gitmodules, except a vendored shellops" {
  declare_imports "strata:" "  commit: $STRATA"

  run self__resolve__imports
  assert_success
  @get commit "$output" '.strata.commit'
  assert_equal "$commit" "$STRATA"
  @get repository "$output" '.strata.repository' none
  assert_equal "$repository" "none"
  @get shell_commit "$output" '."shell-logs".commit'
  assert_equal "$shell_commit" "$LOGS"
  @get via "$output" '."shell-logs".via'
  assert_equal "$via" "strata"
  @get link "$output" '."shell-logs".symlink'
  assert_equal "$link" "shell/.logs"
  @get shell_repository "$output" '."shell-logs".repository' none
  assert_equal "$shell_repository" "none"
  @get shellops "$output" '.shellops' none
  assert_equal "$shellops" "none"
  @len count "$output"
  assert_equal "$count" 2
  assert [ -f "$HOST/.ops/cache/strata/$STRATA/shell/silt/api.sh" ]
  assert [ -f "$HOST/.ops/cache/shell-logs/$LOGS/shell/log/api.sh" ]
}

@test "self__resolve__imports: a declared entry that names a link is recorded with it and with no parent" {
  declare_imports "strata:" "  commit: $STRATA" "  symlink: vendor/strata"

  run self__resolve__imports
  assert_success
  @get link "$output" '.strata.symlink'
  assert_equal "$link" "vendor/strata"
  @get via "$output" '.strata.via' none
  assert_equal "$via" "none"
}

@test "self__resolve__imports: a dependency with a lock contributes the imports of its lock and not its git-channel tools" {
  declare_imports "tool:" "  commit: $TOOL"

  run self__resolve__imports
  assert_success
  @get commit "$output" '.tool.commit'
  assert_equal "$commit" "$TOOL"
  @get helper_commit "$output" '.helper.commit'
  assert_equal "$helper_commit" "$HELPER"
  @get via "$output" '.helper.via'
  assert_equal "$via" "tool"
  @get link "$output" '.helper.symlink' none
  assert_equal "$link" "none"
  @get shellops "$output" '.shellops' none
  assert_equal "$shellops" "none"
  @len count "$output"
  assert_equal "$count" 2
}

@test "self__resolve__imports: a dependency whose lock records no imports contributes the submodules it pins, as one without a lock does" {
  TOOLS_ONLY="$(self__fixture_tools_locked_strata "$FORGE")"
  declare_imports "strata:" "  commit: $TOOLS_ONLY"

  run self__resolve__imports
  assert_success
  @get commit "$output" '.strata.commit'
  assert_equal "$commit" "$TOOLS_ONLY"
  @get shell_commit "$output" '."shell-logs".commit'
  assert_equal "$shell_commit" "$LOGS"
  @get via "$output" '."shell-logs".via'
  assert_equal "$via" "strata"
  @get link "$output" '."shell-logs".symlink'
  assert_equal "$link" "shell/.logs"
  @get shellops "$output" '.shellops' none
  assert_equal "$shellops" "none"
  @len count "$output"
  assert_equal "$count" 2
}

@test "self__resolve__imports: the git channel of tools.yaml is the toolchain's, so it contributes nothing and is not fetched here" {
  declare_tools_git "strata:" "  version: $STRATA" "  repository: ../strata.git"

  run self__resolve__imports
  assert_success
  assert_struct '{}'
  assert [ ! -d "$HOST/.ops/cache/strata" ]
}

@test "self__resolve__imports: a repository reached at the same commit twice is one entry, and at two commits is refused naming both paths" {
  declare_imports "strata:" "  commit: $STRATA" "shell-logs:" "  commit: $LOGS"
  run self__resolve__imports
  assert_success
  @len count "$output"
  assert_equal "$count" 2

  mkdir -p "$FORGE/again"
  __other="$(git__trees__fixture_published "$FORGE/again/shell-logs.git" shell/log/api.sh '# another logger')"
  declare_imports "strata:" "  commit: $STRATA" "shell-logs:" "  commit: $__other" "  repository: $FORGE/again/shell-logs.git"
  run self__resolve__imports
  assert_failure
  assert_output --partial "shell-logs is pinned at two commits: $__other by shell-logs and $LOGS by strata > shell-logs"
}

@test "self__resolve__imports: an entry with no commit is refused, a tree that cannot be fetched fails naming it, and no declaration resolves to nothing" {
  declare_imports "strata: {}"
  run self__resolve__imports
  assert_failure
  assert_output --partial "strata names no commit"

  declare_imports "strata:" "  commit: 0000000000000000000000000000000000000abc"
  run self__resolve__imports
  assert_failure
  assert_output --partial "strata at 0000000000000000000000000000000000000abc could not be fetched"

  rm "$HOST/.ops/config/imports.yaml"
  run self__resolve__imports
  assert_success
  assert_struct '{}'
}

@test "self__resolve__imports: walks a dependency's gitlinks for a caller with IFS unset under set -u" {
  declare_imports "strata:" "  commit: $STRATA"

  run bash -uc 'unset IFS; source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/self/resolve.sh"; self__resolve__imports'
  assert_success
  @get commit "$output" '.strata.commit'
  assert_equal "$commit" "$STRATA"
  @get via "$output" '."shell-logs".via'
  assert_equal "$via" "strata"
}
