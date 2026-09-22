#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/ranges.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets named ranges: a range with a name, so a caller addresses Targets
and never Roles!A2:Y72 again. Listed, found by name, added, updated and
deleted, each change one batchUpdate request over the grid range an A1
range names. A deleted name comes back through the spreadsheet's version
history, which is what lets an agent delete one.
FRAGMENT

: <<'PUB_FUN'
Prints the named ranges of spreadsheet $1 as the account in options $2:
each {namedRangeId, name, range}, the range as Google's grid indexes.

    google__sheets__list_named_ranges 1OtM "$opts"  ->  [{"namedRangeId":"n1a2","name":"Targets","range":{"sheetId":7,"startRowIndex":1,"endRowIndex":72,"startColumnIndex":0,"endColumnIndex":25}}]
PUB_FUN
google__sheets__list_named_ranges() {
  __google__sheets__list_named_ranges__opts="$(@set "$2" '.fields' 'namedRanges')"
  __google__sheets__list_named_ranges__spreadsheet="$(google__sheets__get "$1" "$__google__sheets__list_named_ranges__opts")" || return 1
  @get "$__google__sheets__list_named_ranges__spreadsheet" '.namedRanges' "$(@arr)"
}

: <<'PUB_FUN'
Prints the id of the named range called $2 in spreadsheet $1 as the
account in options $3. A name the spreadsheet lacks is an error, never
an empty id.

    google__sheets__named_range_id 1OtM Targets "$opts"  ->  n1a2
PUB_FUN
google__sheets__named_range_id() {
  __google__sheets__named_range_id__all="$(google__sheets__list_named_ranges "$1" "$3")" || return 1
  __google__sheets__named_range_id__matches="$(@filter "$__google__sheets__named_range_id__all" ".name == \"$2\"")"
  __google__sheets__named_range_id__match="$(@first "$__google__sheets__named_range_id__matches")"
  if ! @defined "$__google__sheets__named_range_id__match"; then
    error "sheets: no named range called '$2' in $1"
    return 1
  fi
  @get "$__google__sheets__named_range_id__match" '.namedRangeId'
}

: <<'PUB_FUN'
Names A1 range $3 of spreadsheet $1 as $2, as the account in options $4,
and prints the named range Google made: {namedRangeId, name, range}.

    google__sheets__add_named_range 1OtM Targets "'Roles'!A2:Y72" "$opts"  ->  {"namedRangeId":"n1a2","name":"Targets","range":{…}}
PUB_FUN
google__sheets__add_named_range() {
  __google__sheets__add_named_range__grid="$(google__sheets__grid_range "$1" "$3" "$4")" || return 1
  __google__sheets__add_named_range__request="$(@obj \
    '.addNamedRange.namedRange.name' "$2" \
    '.addNamedRange.namedRange.range' "$__google__sheets__add_named_range__grid"
  )"
  __google__sheets__add_named_range__reply="$(google__sheets__update "$1" "$__google__sheets__add_named_range__request" "$4")" || return 1
  @get "$__google__sheets__add_named_range__reply" '.addNamedRange.namedRange'
}

: <<'PUB_FUN'
Gives named range $2 of spreadsheet $1 the name $3 and the A1 range $4,
as the account in options $5. Prints nothing; Google answers an update
with an empty reply.

    google__sheets__update_named_range 1OtM n1a2 Targets "'Roles'!A2:Y120" "$opts"
PUB_FUN
google__sheets__update_named_range() {
  __google__sheets__update_named_range__grid="$(google__sheets__grid_range "$1" "$4" "$5")" || return 1
  __google__sheets__update_named_range__id="$(@wrap "$2")"
  __google__sheets__update_named_range__request="$(@obj \
    '.updateNamedRange.namedRange.namedRangeId' "$__google__sheets__update_named_range__id" \
    '.updateNamedRange.namedRange.name' "$3" \
    '.updateNamedRange.namedRange.range' "$__google__sheets__update_named_range__grid" \
    '.updateNamedRange.fields' 'name,range'
  )"
  google__sheets__update "$1" "$__google__sheets__update_named_range__request" "$5" > /dev/null
}

: <<'PUB_FUN'
Deletes named range $2 of spreadsheet $1 as the account in options $3,
the name only and never the cells. Prints nothing.

    google__sheets__delete_named_range 1OtM n1a2 "$opts"
PUB_FUN
google__sheets__delete_named_range() {
  __google__sheets__delete_named_range__id="$(@wrap "$2")"
  __google__sheets__delete_named_range__request="$(@obj '.deleteNamedRange.namedRangeId' "$__google__sheets__delete_named_range__id")"
  google__sheets__update "$1" "$__google__sheets__delete_named_range__request" "$3" > /dev/null
}
