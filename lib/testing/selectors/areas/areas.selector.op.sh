#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/resolver.sh"

:<<'DOC'
The area map as a selector: a changed file maps to the area its source falls
under, a change there selects the area's tests and its importers', and a
file no area covers is one it cannot speak for. A suite marked out_of_tree
is selected whole through the declared edge its depends_on areas make, or
on any change to code when it declares none. Confidence prior: the map is
declared and derived, never observed, so it is never the reason a test is
left out.
DOC

__areas__REACHING="$SHELLOPS_DIR/lib/testing/selectors/areas/reaching.jq"
@selector.areas() {
  :<<'DOC'
The map is a prior.
DOC
  @confidence() {
    printf '%s\n' "$testing__selectors__CONFIDENCE_PRIOR"
  }

  :<<'DOC'
Selects the mapped areas' tests, importers' included, and every out-of-tree
suite the change reaches by declaration, whole; claims every changed file
some area covers by its source or as a declared test. Reads the attached
areas from the context when the caller supplied them, and derives them
otherwise.

args:
  $1  The changed files (struct array)
  $2  The context ({names, added, areas, suites, attached})
DOC
  @select() {
    @let "$2" __areas_select__ names areas suites attached
    __areas_select__unclaimed="$(testing_unmapped_for_paths \
      "$__areas_select__areas" \
      "$1"
    )" || return 1
    __areas_select__claimed="$(@difference "$1" "$__areas_select__unclaimed")"

    if ! @defined "$__areas_select__attached"; then
      __areas_select__attached="$(__areas__attach \
        "$__areas_select__areas" \
        "$__areas_select__names" \
        "$__areas_select__suites"
      )" || return 1
    fi
    __areas_select__tests="$(testing_tests_for_areas \
      "$__areas_select__attached" \
      "$__areas_select__names"
    )" || return 1
    __areas_select__tests="$(__areas__with_reaching_suites \
      "$__areas_select__tests" \
      "$__areas_select__suites" \
      "$__areas_select__names" \
      "$__areas_select__areas"
    )" || return 1
    @unlet __areas_select__ names areas suites attached

    @obj \
      '.tests' "$__areas_select__tests" \
      '.claimed' "$__areas_select__claimed" \
      '.unclaimed' "$__areas_select__unclaimed"
  }
}

:<<'DOC'
The selected tests with every out-of-tree suite the impacted areas reach by
declaration added whole: its every test file, by its root and patterns. A
suite without a root cannot be enumerated and is noted instead.

args:
  $1  The tests selected so far ({<suite>: [files]})
  $2  The effective suites
  $3  The impacted area names
  $4  The flat area map
DOC
__areas__with_reaching_suites() {
  __areas__with_reaching_suites__names="$(@jq "$__areas__REACHING" "$2" \
    --argjson impacted "$3" \
    --argjson areas "$4"
  )" || return 1
  __areas__with_reaching_suites__count="$(@len "$__areas__with_reaching_suites__names")"
  __areas__with_reaching_suites__acc="$1"
  __areas__with_reaching_suites__i=0
  while [ "$__areas__with_reaching_suites__i" -lt "$__areas__with_reaching_suites__count" ]; do
    __areas__with_reaching_suites__suite="$(@get \
      "$__areas__with_reaching_suites__names" \
      ".[$__areas__with_reaching_suites__i]"
    )"
    __areas__with_reaching_suites__acc="$(__areas__with_whole_suite \
      "$__areas__with_reaching_suites__acc" \
      "$__areas__with_reaching_suites__suite" \
      "$(@get "$2" ".\"$__areas__with_reaching_suites__suite\"")"
    )" || return 1
    __areas__with_reaching_suites__i=$((__areas__with_reaching_suites__i + 1))
  done
  printf '%s\n' "$__areas__with_reaching_suites__acc"
}

:<<'DOC'
The selected tests with one suite's every test file set under its name, or
unchanged, with a note, for a suite with no root to enumerate under.

args:
  $1  The tests selected so far
  $2  The suite name
  $3  Its effective config
DOC
__areas__with_whole_suite() {
  __areas__with_whole_suite__root="$(@get "$3" '.root' '')"
  if ! @defined "$__areas__with_whole_suite__root"; then
    log "testing/selectors: areas: out-of-tree suite '$2' has no root to select whole; leaving it to its runner."
    printf '%s\n' "$1"
    return 0
  fi
  log "testing/selectors: areas: the change reaches out-of-tree suite '$2'; selecting it whole."
  __areas__with_whole_suite__files="$(testing_glob_files \
    "$(@arr "$__areas__with_whole_suite__root")" \
    "$(testing_suite_patterns "$3" '.glob')" \
    "$(testing_suite_patterns "$3" '.exclude')"
  )" || return 1
  @set "$1" ".\"$2\"" "$__areas__with_whole_suite__files"
}

:<<'DOC'
The mapped areas and every area that loads one of them, with their tests
attached: what a change to the mapped areas selects from.

args:
  $1  The flat area map
  $2  The mapped area names
  $3  The effective suites
DOC
__areas__attach() {
  __areas__attach__reached="$(testing_with_importers "$1" "$2")" || return 1
  __areas__attach__picked="$(testing_pick_areas "$1" "$__areas__attach__reached")"
  testing_attach_tests "$__areas__attach__picked" "$3"
}
