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
  @get at1 "$output" '.strata.commit'
  assert_equal "$at1" "$STRATA"
  @get at2 "$output" '.strata.repository' none
  assert_equal "$at2" "none"
  @get at3 "$output" '."shell-logs".commit'
  assert_equal "$at3" "$LOGS"
  @get at4 "$output" '."shell-logs".via'
  assert_equal "$at4" "strata"
  @get at5 "$output" '."shell-logs".mount'
  assert_equal "$at5" "shell/.logs"
  @get at6 "$output" '."shell-logs".repository' none
  assert_equal "$at6" "none"
  @get at7 "$output" '.shellops' none
  assert_equal "$at7" "none"
  @len at8 "$output"
  assert_equal "$at8" 2
  assert [ -f "$HOST/.ops/cache/strata/$STRATA/shell/silt/api.sh" ]
  assert [ -f "$HOST/.ops/cache/shell-logs/$LOGS/shell/log/api.sh" ]
}

@test "self__resolve__imports: a dependency with a lock contributes the imports of its lock and not its git-channel tools" {
  declare_imports "tool:" "  commit: $TOOL"

  run self__resolve__imports
  assert_success
  @get at9 "$output" '.tool.commit'
  assert_equal "$at9" "$TOOL"
  @get at10 "$output" '.helper.commit'
  assert_equal "$at10" "$HELPER"
  @get at11 "$output" '.helper.via'
  assert_equal "$at11" "tool"
  @get at12 "$output" '.helper.mount' none
  assert_equal "$at12" "none"
  @get at13 "$output" '.shellops' none
  assert_equal "$at13" "none"
  @len at14 "$output"
  assert_equal "$at14" 2
}

@test "self__resolve__imports: a dependency whose lock records no imports contributes the submodules it pins, as one without a lock does" {
  TOOLS_ONLY="$(self__fixture_tools_locked_strata "$FORGE")"
  declare_imports "strata:" "  commit: $TOOLS_ONLY"

  run self__resolve__imports
  assert_success
  @get at15 "$output" '.strata.commit'
  assert_equal "$at15" "$TOOLS_ONLY"
  @get at16 "$output" '."shell-logs".commit'
  assert_equal "$at16" "$LOGS"
  @get at17 "$output" '."shell-logs".via'
  assert_equal "$at17" "strata"
  @get at18 "$output" '."shell-logs".mount'
  assert_equal "$at18" "shell/.logs"
  @get at19 "$output" '.shellops' none
  assert_equal "$at19" "none"
  @len at20 "$output"
  assert_equal "$at20" 2
}

@test "self__resolve__imports: the git channel of tools.yaml is the toolchain's, so it contributes nothing and is not fetched here" {
  declare_tools_git "strata:" "  version: $STRATA" "  repository: ../strata.git"

  run self__resolve__imports
  assert_success
  @obj at21
  assert_output "$at21"
  assert [ ! -d "$HOST/.ops/cache/strata" ]
}

@test "self__resolve__imports: a repository reached at the same commit twice is one entry, and at two commits is refused naming both paths" {
  declare_imports "strata:" "  commit: $STRATA" "shell-logs:" "  commit: $LOGS"
  run self__resolve__imports
  assert_success
  @len at22 "$output"
  assert_equal "$at22" 2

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
  @obj at23
  assert_output "$at23"
}

@test "self__resolve__imports: walks a dependency's gitlinks for a caller with IFS unset under set -u" {
  declare_imports "strata:" "  commit: $STRATA"

  run bash -uc 'unset IFS; source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/self/resolve.sh"; self__resolve__imports'
  assert_success
  @get at24 "$output" '.strata.commit'
  assert_equal "$at24" "$STRATA"
  @get at25 "$output" '."shell-logs".via'
  assert_equal "$at25" "strata"
}
