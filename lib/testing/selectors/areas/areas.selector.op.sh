#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/resolver.sh"

:<<'DOC'
The area map as a selector: a changed file maps to the area its source
falls under, the area's tests and its importers' are what a change there
selects, and a file no area covers is one it cannot speak for. Trust prior:
the map is declared and derived, never observed, so it is never the reason
a test is left out. See lib/testing/selectors/api.sh for what the roles
mean.
DOC
@selector.areas() {
  :<<'DOC'
The map is a prior.
DOC
  @trust() {
    printf '%s\n' "$testing__selectors__TRUST_PRIOR"
  }

  :<<'DOC'
Selects the tests of the mapped areas in the context, importers' included,
and claims every changed file some area covers, by its source or as a
declared test; the rest are unclaimed. Reads the attached areas from the context
when the caller supplied them, and derives them over the mapped areas and
their importers otherwise.

args:
  $1  The changed files (struct array)
  $2  The context ({names, added, areas, suites, attached})
DOC
  @select() {
    @let "$2" __areas_select__ names areas suites attached
    __areas_select__unclaimed="$(testing_unmapped_for_paths \
      "$__areas_select__areas" "$1")" || return 1
    __areas_select__claimed="$(@difference "$1" "$__areas_select__unclaimed")"

    if ! @defined "$__areas_select__attached"; then
      __areas_select__attached="$(__areas__attach \
        "$__areas_select__areas" \
        "$__areas_select__names" \
        "$__areas_select__suites")" || return 1
    fi
    __areas_select__tests="$(testing_tests_for_areas \
      "$__areas_select__attached" "$__areas_select__names")" || return 1
    @unlet __areas_select__ names areas suites attached

    @obj \
      '.tests' "$__areas_select__tests" \
      '.claimed' "$__areas_select__claimed" \
      '.unclaimed' "$__areas_select__unclaimed"
  }
}

:<<'DOC'
The mapped areas and every area that loads one of them, with their tests
attached: what a change to the mapped areas selects from. A top-level
helper the select role calls, not a contract role.

args:
  $1  The flat area map
  $2  The mapped area names
  $3  The effective suites
DOC
__areas__attach() {
  __areas__attach__reached="$(testing_with_importers "$1" "$2")" || return 1
  testing_attach_tests "$(testing_pick_areas "$1" "$__areas__attach__reached")" "$3"
}
