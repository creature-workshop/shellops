#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Sheets tabs: list, get, add, rename, move, hide and show, duplicate,
delete.

Every change to a spreadsheet's structure is one request in a
spreadsheets.batchUpdate call, so each verb here builds one request and
sends it through google__sheets__batch_update, which the range, formatting and
validation verbs share. A caller names a tab by title; google__sheets__tab_id turns
that into the sheetId Google addresses, and google__sheets__ensure_tab adds the tab
when it is missing so a caller replacing one never branches on existence.

Hide and delete are two verbs. Hiding keeps formulas, named ranges and
comment threads intact and reverses instantly. Deleting is recoverable by
a human through the spreadsheet's version history, which is what lets an
agent do it, but it breaks references into the tab and takes its comment
threads out of view; prefer hiding unless the tab must go.
MODULE

__google__sheets__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'PUB_FUN'
Prints spreadsheet $1 as the account in options $2, the fields the
options name, else the ones spreadsheet.fields names: its id and URL,
its properties, its tabs, and its named ranges.

    google__sheets__get 1OtM "$opts"  ->  {"spreadsheetId":"1OtM…","spreadsheetUrl":"https://docs.google.com/…","properties":{"title":"Job Targets (BIZ-29)","locale":"en_US","timeZone":"Etc/GMT"},"sheets":[{"properties":{"sheetId":0,"title":"Roles","index":0}}]}
PUB_FUN
google__sheets__get() {
  __google__sheets__get__default="$(google__fields "$__google__sheets__DIR/spreadsheet.fields")"
  __google__sheets__get__fields="$(@get "$2" '.fields' "$__google__sheets__get__default")"
  __google__sheets__get__query="$(@obj '.fields' "$__google__sheets__get__fields")"
  google__get sheets "spreadsheets/$1" "$__google__sheets__get__query" "$2"
}

: <<'PUB_FUN'
Sends the batchUpdate requests $2 (an array of request structs) to
spreadsheet $1 as the account in options $3 and prints the replies, one
per request in order.

    google__sheets__batch_update 1OtM "$(@arr "$(@obj '.addSheet.properties.title' 'Over cap')")" "$opts"  ->  [{"addSheet":{"properties":{"sheetId":1834721,"title":"Over cap",…}}}]
PUB_FUN
google__sheets__batch_update() {
  __google__sheets__batch_update__body="$(@obj '.requests' "$2")"
  __google__sheets__batch_update__response="$(google__post sheets "spreadsheets/$1:batchUpdate" "$__google__sheets__batch_update__body" "$(@obj)" "$3")" || return 1
  @get "$__google__sheets__batch_update__response" '.replies' "$(@arr)"
}

: <<'PUB_FUN'
Sends the one batchUpdate request $2 to spreadsheet $1 as the account in
options $3 and prints its reply, an empty struct where Google answers with
none. Every structural verb, here and in the modules beside this one,
sends its one request through here.

    google__sheets__update 1OtM "$(@obj '.addSheet.properties.title' 'Over cap')" "$opts"  ->  {"addSheet":{"properties":{"sheetId":1834721,"title":"Over cap",…}}}
PUB_FUN
google__sheets__update() {
  __google__sheets__update__requests="$(@arr "$2")"
  __google__sheets__update__replies="$(google__sheets__batch_update "$1" "$__google__sheets__update__requests" "$3")" || return 1
  __google__sheets__update__reply="$(@first "$__google__sheets__update__replies")"
  if @defined "$__google__sheets__update__reply"; then
    printf '%s\n' "$__google__sheets__update__reply"
  else
    @obj
  fi
}

: <<'PUB_FUN'
Prints the tabs of spreadsheet $1 as the account in options $2: one row
per tab with sheetId, title, index, hidden, rowCount, columnCount, and
the frozenRows and frozenColumns that stay put while the rest scrolls.

    google__sheets__list_tabs 1OtM "$opts"  ->  [{"sheetId":0,"title":"Targets","index":0,"hidden":false,"rowCount":1000,"columnCount":26,"frozenRows":1,"frozenColumns":0},…]
PUB_FUN
google__sheets__list_tabs() {
  __google__sheets__list_tabs__fields="$(google__fields "$__google__sheets__DIR/tabs.fields")"
  __google__sheets__list_tabs__opts="$(@set "$2" '.fields' "$__google__sheets__list_tabs__fields")"
  __google__sheets__list_tabs__spreadsheet="$(google__sheets__get "$1" "$__google__sheets__list_tabs__opts")" || return 1
  @jq "$__google__sheets__DIR/tabs.jq" "$__google__sheets__list_tabs__spreadsheet"
}

: <<'FUN'
Succeeds when tab $1 carries the title $2: the predicate @find runs over a
listing.
FUN
__google__sheets__tab_titled() {
  [ "$(@get "$1" '.title' '')" = "$2" ]
}

: <<'FUN'
Prints the tab titled $2 in spreadsheet $1 as the account in options $3,
one row as google__sheets__list_tabs prints it, or null when no tab carries the
title.
FUN
__google__sheets__find_tab() {
  __google__sheets__find_tab__tabs="$(google__sheets__list_tabs "$1" "$3")" || return 1
  @find __google__sheets__tab_titled "$__google__sheets__find_tab__tabs" "$2"
}

: <<'PUB_FUN'
Prints the tab titled $2 in spreadsheet $1 as the account in options $3,
one row as google__sheets__list_tabs prints it, or fails naming the title when no
tab carries it.

    google__sheets__get_tab 1OtM "Over cap" "$opts"  ->  {"sheetId":1834721,"title":"Over cap","index":2,"hidden":false,"rowCount":1000,"columnCount":26}
PUB_FUN
google__sheets__get_tab() {
  __google__sheets__get_tab__tab="$(__google__sheets__find_tab "$1" "$2" "$3")" || return 1
  if ! @defined "$__google__sheets__get_tab__tab"; then
    error "sheets: no tab titled '$2' in spreadsheet $1"
    return 1
  fi
  printf '%s\n' "$__google__sheets__get_tab__tab"
}

: <<'PUB_FUN'
Prints the sheetId of the tab titled $2 in spreadsheet $1 as the account
in options $3, or fails naming the title when no tab carries it.

    google__sheets__tab_id 1OtM "Over cap" "$opts"  ->  1834721
PUB_FUN
google__sheets__tab_id() {
  __google__sheets__tab_id__tab="$(google__sheets__get_tab "$1" "$2" "$3")" || return 1
  @get "$__google__sheets__tab_id__tab" '.sheetId'
}

: <<'PUB_FUN'
Adds a tab titled $2 to spreadsheet $1 as the account in options $3 and
prints its properties, sheetId included.

    google__sheets__add_tab 1OtM "Over cap" "$opts"  ->  {"sheetId":1834721,"title":"Over cap","index":2,…}
PUB_FUN
google__sheets__add_tab() {
  __google__sheets__add_tab__request="$(@obj '.addSheet.properties.title' "$2")"
  __google__sheets__add_tab__reply="$(google__sheets__update "$1" "$__google__sheets__add_tab__request" "$3")" || return 1
  @get "$__google__sheets__add_tab__reply" '.addSheet.properties'
}

: <<'PUB_FUN'
Prints the sheetId of the tab titled $2 in spreadsheet $1, adding the tab
when no tab carries the title, as the account in options $3: a caller
replacing a tab never branches on whether it exists.

    google__sheets__ensure_tab 1OtM "Over cap" "$opts"  ->  1834721
PUB_FUN
google__sheets__ensure_tab() {
  __google__sheets__ensure_tab__tab="$(__google__sheets__find_tab "$1" "$2" "$3")" || return 1
  if @defined "$__google__sheets__ensure_tab__tab"; then
    @get "$__google__sheets__ensure_tab__tab" '.sheetId'
    return 0
  fi
  __google__sheets__ensure_tab__added="$(google__sheets__add_tab "$1" "$2" "$3")" || return 1
  @get "$__google__sheets__ensure_tab__added" '.sheetId'
}

: <<'FUN'
Sets the properties $3 (a struct of SheetProperties fields) of the tab
titled $2 in spreadsheet $1, naming them in the fields mask $4, as the
account in options $5. Prints nothing; Google answers a property update
with an empty reply.
FUN
__google__sheets__set_tab_properties() {
  __google__sheets__set_tab_properties__id="$(google__sheets__tab_id "$1" "$2" "$5")" || return 1
  __google__sheets__set_tab_properties__request="$(@obj \
    '.updateSheetProperties.properties' "$(@set "$3" '.sheetId' "$__google__sheets__set_tab_properties__id")" \
    '.updateSheetProperties.fields' "$4"
  )"
  google__sheets__update "$1" "$__google__sheets__set_tab_properties__request" "$5" > /dev/null
}

: <<'PUB_FUN'
Renames the tab titled $2 in spreadsheet $1 to $3 as the account in
options $4.
PUB_FUN
google__sheets__rename_tab() {
  __google__sheets__set_tab_properties "$1" "$2" "$(@obj '.title' "$3")" title "$4"
}

: <<'PUB_FUN'
Moves the tab titled $2 in spreadsheet $1 to position $3, counted from 0
on the left, as the account in options $4.
PUB_FUN
google__sheets__move_tab() {
  __google__sheets__set_tab_properties "$1" "$2" "$(@obj '.index' "$3")" index "$4"
}

: <<'PUB_FUN'
Hides the tab titled $2 in spreadsheet $1 as the account in options $3:
the reversible way to take a tab out of the way, keeping everything that
points at it.
PUB_FUN
google__sheets__hide_tab() {
  __google__sheets__set_tab_properties "$1" "$2" "$(@obj '.hidden' true)" hidden "$3"
}

: <<'PUB_FUN'
Shows the hidden tab titled $2 in spreadsheet $1 again as the account in
options $3.
PUB_FUN
google__sheets__show_tab() {
  __google__sheets__set_tab_properties "$1" "$2" "$(@obj '.hidden' false)" hidden "$3"
}

: <<'PUB_FUN'
Copies the tab titled $2 in spreadsheet $1 to a new tab titled $3, placed
right after the source, as the account in options $4, and prints the new
tab's properties.

    google__sheets__duplicate_tab 1OtM "Targets" "Targets (backup)" "$opts"  ->  {"sheetId":905113,"title":"Targets (backup)","index":1,…}
PUB_FUN
google__sheets__duplicate_tab() {
  __google__sheets__duplicate_tab__source="$(google__sheets__get_tab "$1" "$2" "$4")" || return 1
  @let "$__google__sheets__duplicate_tab__source" __google__sheets__duplicate_tab__ sheetId index
  __google__sheets__duplicate_tab__request="$(@obj \
    '.duplicateSheet.sourceSheetId' "$__google__sheets__duplicate_tab__sheetId" \
    '.duplicateSheet.insertSheetIndex' "$((__google__sheets__duplicate_tab__index + 1))" \
    '.duplicateSheet.newSheetName' "$3"
  )"
  __google__sheets__duplicate_tab__reply="$(google__sheets__update "$1" "$__google__sheets__duplicate_tab__request" "$4")" || return 1
  @get "$__google__sheets__duplicate_tab__reply" '.duplicateSheet.properties'
  __google__sheets__duplicate_tab__status=$?
  @unlet __google__sheets__duplicate_tab__ sheetId index
  return "$__google__sheets__duplicate_tab__status"
}

: <<'PUB_FUN'
Deletes the tab titled $2 from spreadsheet $1 as the account in options
$3. A human can bring it back from the spreadsheet's version history, but
formulas and named ranges pointing into it break and its comment threads
leave view, so hide the tab unless it must go. Google refuses to delete
the last tab.
PUB_FUN
google__sheets__delete_tab() {
  __google__sheets__delete_tab__id="$(google__sheets__tab_id "$1" "$2" "$3")" || return 1
  google__sheets__update "$1" "$(@obj '.deleteSheet.sheetId' "$__google__sheets__delete_tab__id")" "$3" > /dev/null
}
