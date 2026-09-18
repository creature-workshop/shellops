#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
Selectors: the plugins that answer "for these changed files, which tests",
and the trust each answer carries.

A selector is a plugin of kind selector (lib/kinds/api.sh says how a kind
loads), a file named <id>.selector.op.sh defining @selector.<id>() with
these roles:

  @trust                    The trust its answer carries, one word of
                            testing__selectors__TRUST: ground_truth, an
                            answer that may be the reason a test is left
                            out; prior, an answer selected as it stands
                            but never the last word on a file; advisory,
                            an answer that may add tests and never claims
                            a file.
  @select <changed> <context>
                            Prints {tests, claimed, unclaimed}: the tests
                            it selects, keyed by suite; the changed files it
                            can speak for; and the changed files it cannot.
                            The context is {names, added, areas, suites,
                            attached}: the mapped area names selection is
                            asked for, the review's added files, the flat
                            area map, the effective suites, and, when the
                            caller has it, the attached areas (from
                            testing_attach_tests) so a selector that reads
                            them need not derive them again.

Dispatch (lib/testing/dispatch.sh) runs every registered selector and
unions their tests. A changed file is settled once a ground_truth selector
claims it; a file only prior selectors claim selects as it stands; a file
no selector claims widens the run, the mapping-drift rule read over every
selector. The widening rules above selection, a forced run, a remapped
config, a full_suite area, an untested area, no labels, are dispatch's and
no selector's.

Importing this module loads every selector under lib/testing/selectors.
DOC

@enum testing__selectors__TRUST GROUND_TRUTH PRIOR ADVISORY

__testing__selectors__ROLES="select trust"
__testing__selectors__REQUIRED="select trust"
__testing__selectors__DIR="$SHELLOPS_DIR/lib/testing/selectors"
__testing__selectors__NL="
"

: <<'DOC'
Loads and registers the selector <id>, whose plugin file has been imported,
then holds its trust to the set: a selector whose trust is no word of
testing__selectors__TRUST fails to load, naming the word. See kinds_load.

Usage: testing__selectors__load <id>
DOC
testing__selectors__load() {
  kinds_load selector "$1" "$__testing__selectors__ROLES" "$__testing__selectors__REQUIRED" || return 1
  __testing__selectors__load__trust="$(kinds_call selector "$1" trust)" || return 1
  if ! testing__selectors__TRUST_is "$__testing__selectors__load__trust"; then
    error "testing/selectors: selector '$1' answers trust '$__testing__selectors__load__trust', not one of $(@join "$(@enum_values testing__selectors__TRUST)" ', ')"
    return 1
  fi
}

: <<'DOC'
Finds and loads every selector under <root>; a root that is not a directory
holds none. Every selector loaded is then held to the trust set, as
testing__selectors__load holds one. See kinds_scan.

Usage: testing__selectors__load_all <root>
DOC
testing__selectors__load_all() {
  if [ ! -d "$1" ]; then
    return 0
  fi

  kinds_scan selector "$1" "$__testing__selectors__ROLES" "$__testing__selectors__REQUIRED" || return 1
  __testing__selectors__each_id __testing__selectors__hold_trust
}

: <<'DOC'
Runs <fn> once per registered selector id, in load order, in this shell, and
stops at the first that fails, returning its status: the loop a check over
every selector needs, since a fold cannot carry a failure out.

args:
  $1  The function, called with one id
  $@  Its further arguments
DOC
__testing__selectors__each_id() {
  __testing__selectors__each_id__fn="$1"
  shift
  __testing__selectors__each_id__ids="$(@join "$(kinds_names selector)" "$__testing__selectors__NL")"
  while IFS= read -r __testing__selectors__each_id__id; do
    @defined "$__testing__selectors__each_id__id" || continue
    "$__testing__selectors__each_id__fn" "$__testing__selectors__each_id__id" "$@" || return 1
  done <<EOF
$__testing__selectors__each_id__ids
EOF
}

: <<'DOC'
Holds one loaded selector's trust to the set, as testing__selectors__load
does for a selector loaded on its own.

args:
  $1  The selector id
DOC
__testing__selectors__hold_trust() {
  __testing__selectors__hold_trust__trust="$(kinds_call selector "$1" trust)" || return 1
  if ! testing__selectors__TRUST_is "$__testing__selectors__hold_trust__trust"; then
    error "testing/selectors: selector '$1' answers trust '$__testing__selectors__hold_trust__trust', not one of $(@join "$(@enum_values testing__selectors__TRUST)" ', ')"
    return 1
  fi
}

: <<'DOC'
Prints the ids of every registered selector, as a struct array, in load
order.

Usage: testing__selectors__names
DOC
testing__selectors__names() {
  kinds_names selector
}

: <<'DOC'
Prints the trust the selector <id> answers with.

Usage: testing__selectors__trust <id>
DOC
testing__selectors__trust() {
  kinds_call selector "$1" trust
}

: <<'DOC'
Prints what the selector <id> selects for the changed files in the context:
{tests, claimed, unclaimed}, as its @select role answers.

Usage: testing__selectors__select <id> <changed> <context>
DOC
testing__selectors__select() {
  kinds_call selector "$1" select "$2" "$3"
}

: <<'DOC'
Prints every registered selector's answer for the changed files in the
context, as a struct array of {id, trust, tests, claimed, unclaimed} in
load order. Fails, and prints nothing, when a selector fails to answer: a
plan cannot stand on a selector that did not answer.

  testing__selectors__selections '["lib/string/api.sh"]' "$context"
  ->  [{"id": "areas", "trust": "prior",
        "tests": {"unit": ["test/string.api.bats"]},
        "claimed": ["lib/string/api.sh"], "unclaimed": []}]

args:
  $1  The changed files (struct array)
  $2  The context, as @select takes it
DOC
testing__selectors__selections() {
  __testing__selectors__selections__acc="$(@arr)"
  __testing__selectors__each_id __testing__selectors__selection "$1" "$2" || return 1
  printf '%s\n' "$__testing__selectors__selections__acc"
}

: <<'DOC'
Appends one selector's answer, with its id and trust, to
__testing__selectors__selections__acc. Fails when the selector does not
answer.

args:
  $1  The selector id
  $2  The changed files
  $3  The context
DOC
__testing__selectors__selection() {
  __testing__selectors__selection__answer="$(testing__selectors__select "$1" "$2" "$3")" || return 1

  __testing__selectors__selections__acc="$(@push "$__testing__selectors__selections__acc" "$(@set "$__testing__selectors__selection__answer" \
    '.id' "$(@wrap "$1")" \
    '.trust' "$(@wrap "$(testing__selectors__trust "$1")")"
  )")"
}

testing__selectors__load_all "$__testing__selectors__DIR"
