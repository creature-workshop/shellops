#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/api.sh" \
  "$SHELLOPS_DIR/lib/google/sheets/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Sheets spreadsheets: the file as the Sheets API sees it, created with
its first tabs and renamed. google__sheets__get, beside the tab verbs, reads one.

Google gives a service account no storage of its own, so the Sheets
API's create, which lands in the account's root, is refused. A create
goes through the Drive file client instead, straight into the folder
the options' parent names, and names its first tabs in one batchUpdate
after: the default tab takes the first title and the rest are added.
Removal is the Drive file's trash, google__drive__trash_file, and nothing here
spells it twice.
FRAGMENT

__google__sheets__spreadsheet__DIR="$SHELLOPS_DIR/lib/google/sheets"

: <<'FUN'
Prints the requests that give a new spreadsheet's default tab, sheetId
$1, the first of titles $2 and add the rest, one addSheet each.

    __google__sheets__spreadsheet__first_tabs 0 "$(@arr Leads Calls)"  ->  [{"updateSheetProperties":{"properties":{"sheetId":0,"title":"Leads"},"fields":"title"}},{"addSheet":{"properties":{"title":"Calls"}}}]
FUN
__google__sheets__spreadsheet__first_tabs() {
  @jq "$__google__sheets__spreadsheet__DIR/first_tabs.jq" "$2" -c --argjson sheet_id "$1"
}

: <<'FUN'
Names the first tabs of spreadsheet $1 after titles $2, an array, as the
account in options $3: the default tab takes the first title and the
rest are added beside it. No titles leaves the default tab as it is.
FUN
__google__sheets__spreadsheet__name_tabs() {
  if [ "$(@len "$2")" -eq 0 ]; then
    return 0
  fi
  __google__sheets__spreadsheet__name_tabs__tabs="$(google__sheets__list_tabs "$1" "$3")" || return 1
  __google__sheets__spreadsheet__name_tabs__first="$(@first "$__google__sheets__spreadsheet__name_tabs__tabs")"
  __google__sheets__spreadsheet__name_tabs__default="$(@get "$__google__sheets__spreadsheet__name_tabs__first" '.sheetId')"
  __google__sheets__spreadsheet__name_tabs__requests="$(__google__sheets__spreadsheet__first_tabs "$__google__sheets__spreadsheet__name_tabs__default" "$2")"
  google__sheets__batch_update "$1" "$__google__sheets__spreadsheet__name_tabs__requests" "$3" > /dev/null
}

: <<'PUB_FUN'
Creates a spreadsheet titled $1 with the tabs $2 names, an array of
titles or nothing for Google's one default tab, under the folder the
options' parent names, as the account in options $3, and prints its id
and URL. A create without a parent is refused before any request, since
the account has nowhere else to put it.

    google__sheets__create "Pipeline Outreach (BIZ-18)" "$(@arr Leads Calls)" "$(@set "$opts" '.parent' "$folder")"  ->  {"spreadsheetId":"19wK…","spreadsheetUrl":"https://docs.google.com/spreadsheets/d/19wK…/edit?usp=drivesdk"}
PUB_FUN
google__sheets__create() {
  __google__sheets__create__parent="$(@get "$3" '.parent' '')"
  if ! @defined "$__google__sheets__create__parent"; then
    error "sheets: a spreadsheet needs the folder it belongs in, the options' parent; the account has no root of its own"
    return 1
  fi
  __google__sheets__create__tabs="$2"
  if ! @defined "$__google__sheets__create__tabs"; then
    __google__sheets__create__tabs="$(@arr)"
  fi
  __google__sheets__create__opts="$(@set "$3" '.fields' 'id,webViewLink')"
  __google__sheets__create__file="$(google__drive__create_native "$1" "$DRIVE_SPREADSHEET_MIME" "$__google__sheets__create__parent" "$__google__sheets__create__opts")" || return 1
  @let "$__google__sheets__create__file" __google__sheets__create__ id webViewLink
  __google__sheets__spreadsheet__name_tabs "$__google__sheets__create__id" "$__google__sheets__create__tabs" "$3" || return 1
  @obj '.spreadsheetId' "$__google__sheets__create__id" '.spreadsheetUrl' "$__google__sheets__create__webViewLink"
  @unlet __google__sheets__create__ id webViewLink
}

: <<'PUB_FUN'
Renames spreadsheet $1 to $2 as the account in options $3. Prints
nothing; Google answers a property update with an empty reply.

    google__sheets__rename 1OtM "Job Targets (BIZ-29), 2026 Q4" "$opts"
PUB_FUN
google__sheets__rename() {
  __google__sheets__rename__request="$(@obj \
    '.updateSpreadsheetProperties.properties.title' "$2" \
    '.updateSpreadsheetProperties.fields' title
  )"
  google__sheets__update "$1" "$__google__sheets__rename__request" "$3" > /dev/null
}
