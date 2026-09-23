# lib/google/sheets/api.sh (module)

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

## Public functions

### `google__sheets__get`

Prints spreadsheet $1 as the account in options $2, the fields the
options name, else the ones spreadsheet.fields names: its id and URL,
its properties, its tabs, and its named ranges.

    google__sheets__get 1OtM "$opts"  ->  {"spreadsheetId":"1OtM…","spreadsheetUrl":"https://docs.google.com/…","properties":{"title":"Job Targets (BIZ-29)","locale":"en_US","timeZone":"Etc/GMT"},"sheets":[{"properties":{"sheetId":0,"title":"Roles","index":0}}]}

### `google__sheets__batch_update`

Sends the batchUpdate requests $2 (an array of request structs) to
spreadsheet $1 as the account in options $3 and prints the replies, one
per request in order.

    google__sheets__batch_update 1OtM "$(@arr "$(@obj '.addSheet.properties.title' 'Over cap')")" "$opts"  ->  [{"addSheet":{"properties":{"sheetId":1834721,"title":"Over cap",…}}}]

### `google__sheets__update`

Sends the one batchUpdate request $2 to spreadsheet $1 as the account in
options $3 and prints its reply, an empty struct where Google answers with
none. Every structural verb, here and in the modules beside this one,
sends its one request through here.

    google__sheets__update 1OtM "$(@obj '.addSheet.properties.title' 'Over cap')" "$opts"  ->  {"addSheet":{"properties":{"sheetId":1834721,"title":"Over cap",…}}}

### `google__sheets__list_tabs`

Prints the tabs of spreadsheet $1 as the account in options $2: one row
per tab with sheetId, title, index, hidden, rowCount, columnCount, and
the frozenRows and frozenColumns that stay put while the rest scrolls.

    google__sheets__list_tabs 1OtM "$opts"  ->  [{"sheetId":0,"title":"Targets","index":0,"hidden":false,"rowCount":1000,"columnCount":26,"frozenRows":1,"frozenColumns":0},…]

### `google__sheets__get_tab`

Prints the tab titled $2 in spreadsheet $1 as the account in options $3,
one row as google__sheets__list_tabs prints it, or fails naming the title when no
tab carries it.

    google__sheets__get_tab 1OtM "Over cap" "$opts"  ->  {"sheetId":1834721,"title":"Over cap","index":2,"hidden":false,"rowCount":1000,"columnCount":26}

### `google__sheets__tab_id`

Prints the sheetId of the tab titled $2 in spreadsheet $1 as the account
in options $3, or fails naming the title when no tab carries it.

    google__sheets__tab_id 1OtM "Over cap" "$opts"  ->  1834721

### `google__sheets__add_tab`

Adds a tab titled $2 to spreadsheet $1 as the account in options $3 and
prints its properties, sheetId included.

    google__sheets__add_tab 1OtM "Over cap" "$opts"  ->  {"sheetId":1834721,"title":"Over cap","index":2,…}

### `google__sheets__ensure_tab`

Prints the sheetId of the tab titled $2 in spreadsheet $1, adding the tab
when no tab carries the title, as the account in options $3: a caller
replacing a tab never branches on whether it exists.

    google__sheets__ensure_tab 1OtM "Over cap" "$opts"  ->  1834721

### `google__sheets__rename_tab`

Renames the tab titled $2 in spreadsheet $1 to $3 as the account in
options $4.

### `google__sheets__move_tab`

Moves the tab titled $2 in spreadsheet $1 to position $3, counted from 0
on the left, as the account in options $4.

### `google__sheets__hide_tab`

Hides the tab titled $2 in spreadsheet $1 as the account in options $3:
the reversible way to take a tab out of the way, keeping everything that
points at it.

### `google__sheets__show_tab`

Shows the hidden tab titled $2 in spreadsheet $1 again as the account in
options $3.

### `google__sheets__duplicate_tab`

Copies the tab titled $2 in spreadsheet $1 to a new tab titled $3, placed
right after the source, as the account in options $4, and prints the new
tab's properties.

    google__sheets__duplicate_tab 1OtM "Targets" "Targets (backup)" "$opts"  ->  {"sheetId":905113,"title":"Targets (backup)","index":1,…}

### `google__sheets__delete_tab`

Deletes the tab titled $2 from spreadsheet $1 as the account in options
$3. A human can bring it back from the spreadsheet's version history, but
formulas and named ranges pointing into it break and its comment threads
leave view, so hide the tab unless it must go. Google refuses to delete
the last tab.

## Private functions

- `__google__sheets__tab_titled`
- `__google__sheets__find_tab`
- `__google__sheets__set_tab_properties`

