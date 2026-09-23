# lib/google/sheets/spec.sh

*Undocumented.*

## Public functions

### `google__sheets__spec_file`

A spec is the Sheets API's own object for a chart or a pivot table, kept
in a JSON file beside the caller and passed through, never spelled in a
string. This reads one and refuses a file that is missing or holds
anything but an object.

    google__sheets__spec_file per-week.json  ->  {"title":"Applications per week","basicChart":{…}}

## Private functions


