# lib/google/sheets/named.sh (fragment)

Sheets named ranges: a range with a name, so a caller addresses Targets
and never Roles!A2:Y72 again. Listed, found by name, added, updated and
deleted, each change one batchUpdate request over the grid range an A1
range names. A deleted name comes back through the spreadsheet's version
history, which is what lets an agent delete one.

## Public functions

### `google__sheets__list_named_ranges`

Prints the named ranges of spreadsheet $1 as the account in options $2:
each {namedRangeId, name, range}, the range as Google's grid indexes.

    google__sheets__list_named_ranges 1OtM "$opts"  ->  [{"namedRangeId":"n1a2","name":"Targets","range":{"sheetId":7,"startRowIndex":1,"endRowIndex":72,"startColumnIndex":0,"endColumnIndex":25}}]

### `google__sheets__named_range_id`

Prints the id of the named range called $2 in spreadsheet $1 as the
account in options $3. A name the spreadsheet lacks is an error, never
an empty id.

    google__sheets__named_range_id 1OtM Targets "$opts"  ->  n1a2

### `google__sheets__add_named_range`

Names A1 range $3 of spreadsheet $1 as $2, as the account in options $4,
and prints the named range Google made: {namedRangeId, name, range}.

    google__sheets__add_named_range 1OtM Targets "'Roles'!A2:Y72" "$opts"  ->  {"namedRangeId":"n1a2","name":"Targets","range":{…}}

### `google__sheets__update_named_range`

Gives named range $2 of spreadsheet $1 the name $3 and the A1 range $4,
as the account in options $5. Prints nothing; Google answers an update
with an empty reply.

    google__sheets__update_named_range 1OtM n1a2 Targets "'Roles'!A2:Y120" "$opts"

### `google__sheets__delete_named_range`

Deletes named range $2 of spreadsheet $1 as the account in options $3,
the name only and never the cells. Prints nothing.

    google__sheets__delete_named_range 1OtM n1a2 "$opts"

## Private functions


