# lib/google/sheets/spreadsheet.sh (fragment)

Sheets spreadsheets: the file as the Sheets API sees it, created with
its first tabs and renamed. google__sheets__get, beside the tab verbs, reads one.

Google gives a service account no storage of its own, so the Sheets
API's create, which lands in the account's root, is refused. A create
goes through the Drive file client instead, straight into the folder
the options' parent names, and names its first tabs in one batchUpdate
after: the default tab takes the first title and the rest are added.
Removal is the Drive file's trash, google__drive__trash_file, and nothing here
spells it twice.

## Public functions

### `google__sheets__create`

Creates a spreadsheet titled $1 with the tabs $2 names, an array of
titles or nothing for Google's one default tab, under the folder the
options' parent names, as the account in options $3, and prints its id
and URL. A create without a parent is refused before any request, since
the account has nowhere else to put it.

    google__sheets__create "Pipeline Outreach (BIZ-18)" "$(@arr Leads Calls)" "$(@set "$opts" '.parent' "$folder")"  ->  {"spreadsheetId":"19wK…","spreadsheetUrl":"https://docs.google.com/spreadsheets/d/19wK…/edit?usp=drivesdk"}

### `google__sheets__rename`

Renames spreadsheet $1 to $2 as the account in options $3. Prints
nothing; Google answers a property update with an empty reply.

    google__sheets__rename 1OtM "Job Targets (BIZ-29), 2026 Q4" "$opts"

## Private functions

- `__google__sheets__spreadsheet__first_tabs`
- `__google__sheets__spreadsheet__name_tabs`

