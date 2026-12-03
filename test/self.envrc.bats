#!/usr/bin/env bats
# shellcheck disable=SC2016  # the asserted lines are the template's own text, unexpanded

# The .envrc init writes into a fresh repository. PROJ is assigned and then
# exported, so the file passes shellcheck. self__envrc__ensure writes it.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/envrc.sh"
}

@test "self__envrc__ensure: writes a .envrc that assigns PROJ and exports it on the next line" {
  __dir="$BATS_TEST_TMPDIR/fresh"
  mkdir -p "$__dir"

  self__envrc__ensure "$__dir"

  run cat "$__dir/.envrc"
  assert_success
  assert_line '#!/usr/bin/env bash'
  assert_line '# shellcheck disable=SC1091'
  assert_line 'PROJ="$(git rev-parse --show-toplevel)"'
  assert_line 'export PROJ'
  assert_line 'source "$PROJ/shell/.ops/.envrc"'
  refute_output --partial 'export PROJ="$('
  cmp -s "$SHELLOPS_DIR/lib/self/envrc.template.sh" "$__dir/.envrc"
}

@test "self__envrc__ensure: the .envrc it writes passes shellcheck" {
  command -v shellcheck >/dev/null 2>&1 || skip "shellcheck not installed"

  __dir="$BATS_TEST_TMPDIR/fresh"
  mkdir -p "$__dir"
  self__envrc__ensure "$__dir"

  run shellcheck "$__dir/.envrc"
  assert_success
  assert_output ""
}
