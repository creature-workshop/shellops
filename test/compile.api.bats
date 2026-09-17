#!/usr/bin/env bats
# shellcheck disable=SC2016  # the shim line under test is literal text, expanded when sourced
# lib/compile: a source under lib/ is a type plugin, a plugin of another
# kind, or a module; its compiled path is where the importer places it; a
# module's shim is the template filled in, with the module's reason when it
# gives one; and a compiled copy whose source is gone is left behind.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/api.sh" "$SHELLOPS_DIR/lib/compile/api.sh"
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ/lib"
  cd "$PROJ" || exit 1
}

@test "compile__source_kind and compile__compiled_path: a type plugin lowers to .type.sh, a module keeps its path, both under the importer's tree" {
  assert_equal "$(compile__source_kind lib/structs/types/int.type.op.sh)" "$__compile__KIND_TYPE"
  assert_equal "$(compile__source_kind lib/x.runner.op.sh)" "$__compile__KIND_PLUGIN"
  assert_equal "$(compile__source_kind lib/git/api.sh)" "$__compile__KIND_MODULE"

  assert_equal "$(compile__compiled_path lib/structs/types/int.type.op.sh)" ".ops/__compiled__/lib/structs/types/int.type.sh"
  assert_equal "$(compile__compiled_path lib/git/api.sh)" ".ops/__compiled__/lib/git/api.sh"
}

@test "compile__shim: fills the template with the module, its owner's variable and its reason, and drops the reason line when there is none" {
  printf '#!/bin/sh\n# shim: an experiment the engine has no kind for yet\nhello() { :; }\n' > lib/greet.sh
  run compile__shim lib/greet.sh
  assert_success
  assert_output "$(cat "$SHELLOPS_DIR/test/fixtures/compile/greet.shim.fixture.sh")"

  printf '#!/bin/sh\nhello() { :; }\n' > lib/greet.sh
  run compile__shim lib/greet.sh
  refute_output --partial "# shim:"
  assert_line --index 4 '. "$PROJ/lib/greet.sh"'
}

@test "compile__left_behind: names a compiled copy with no source, a module or a lowered type, and nothing that still has one" {
  mkdir -p .ops/__compiled__/lib/types
  printf 'hello() { :; }\n' > lib/greet.sh
  printf 'x\n' > .ops/__compiled__/lib/greet.sh
  printf 'x\n' > .ops/__compiled__/lib/gone.sh
  printf 'x\n' > .ops/__compiled__/lib/types/seconds.type.sh

  run compile__left_behind
  assert_line ".ops/__compiled__/lib/gone.sh"
  assert_line ".ops/__compiled__/lib/types/seconds.type.sh"
  refute_line ".ops/__compiled__/lib/greet.sh"
}
