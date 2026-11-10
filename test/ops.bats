#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # each case sets PROJ for itself
# The ops dispatcher: a command shellops has no cli/ for runs as the cli/ of
# the first tool the lock pins that carries one, PROJ's trees before
# shellops' own and fetched when the pins do not stand yet; a command
# nothing carries fails naming it and what to declare; and with no command
# the listing has shellops' own and the pinned tools', each once with its
# tool.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/fixtures.sh"
  import "$SHELLOPS_DIR/lib/self/dependencies/api.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  TOOL="$(self__fixture_command_forge "$FORGE/tool.git" docs)"
  HOST="$BATS_TEST_TMPDIR/host"
  git__trees__fixture_host "$HOST" "$FORGE"
  @obj __setup__obj_1 '.version' "$TOOL" '.repository' ../tool.git
  @obj __setup__obj_2 '.tool' "$__setup__obj_1"
  @obj __setup__obj_3 '.git' "$__setup__obj_2"
  self__dependencies__set_tools "$__setup__obj_3" "$HOST"
  export PROJ="$HOST"
}

@test "ops: runs the pinned tool's command with the arguments as given, the host's tree before shellops' shell-docs, fetching it when the pins do not stand yet" {
  run --separate-stderr "$SHELLOPS_DIR/ops" docs one "two words"
  assert_success
  assert_line --index 0 "docs"
  assert_line --index 1 "one"
  assert_line --index 2 "two words"
  assert [ -x "$HOST/.ops/cache/tool/$TOOL/cli/docs" ]
}

@test "ops: a command neither shellops nor a pinned tool carries fails naming it and what to declare" {
  run "$SHELLOPS_DIR/ops" nope
  assert_failure
  assert_line "ops: unknown command 'nope'"
  assert_line --partial ".ops/config/tools.yaml"
}

@test "ops: with no command, lists shellops' own commands and then each command a pinned tool carries, once, with its tool" {
  run "$SHELLOPS_DIR/ops"
  assert_failure
  assert_line "Commands:"
  assert_line "  compile"
  assert_line "  docs (tool)"
  assert_line "  lint (shell-lint)"
  refute_line "  docs (shell-docs)"
}
