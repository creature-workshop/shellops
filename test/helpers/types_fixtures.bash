#!/usr/bin/env bash

: <<'DOC'
Fixture plumbing for the type tests: the type plugins under fixtures/types
lowered into a compiled tree the loader resolves, so a test loads them the
way structs loads its own and nothing lowered is tracked. Load after
helpers/setup.bash.
DOC

: <<'DOC'
Lowers every <name>.type.op.sh under fixtures/types into
<proj>/.ops/__compiled__/lib/types, so that with PROJ=<proj>,
@load_types "$PROJ/lib/types" reads them. Prints the directory written.

Usage: lowered_fixture_types <proj>
DOC
lowered_fixture_types() {
  __lowered_fixture_types__out="$1/.ops/__compiled__/lib/types"
  mkdir -p "$__lowered_fixture_types__out"
  for __lowered_fixture_types__src in "$TEST_DIR"/fixtures/types/*.type.op.sh; do
    __lowered_fixture_types__name="${__lowered_fixture_types__src##*/}"
    __lowered_fixture_types__name="${__lowered_fixture_types__name%.type.op.sh}"
    @type_methods __lowered_fixture_types__type_methods_1
    @type_required __lowered_fixture_types__type_required_2
    kinds__lower type "$__lowered_fixture_types__name" "$__lowered_fixture_types__type_methods_1" "$__lowered_fixture_types__type_required_2" "$__lowered_fixture_types__src" \
      > "$__lowered_fixture_types__out/$__lowered_fixture_types__name.type.sh"
  done
  printf '%s\n' "$__lowered_fixture_types__out"
}
