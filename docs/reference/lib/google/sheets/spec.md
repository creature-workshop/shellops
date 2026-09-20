# lib/google/sheets/spec.sh

*Undocumented.*

## Public functions

### `sheets_spec_file`

A spec is the Sheets API's own object for a chart or a pivot table, kept
in a JSON file beside the caller and passed through, never spelled in a
string. This reads one and refuses a file that is missing or holds
anything but an object.

    sheets_spec_file per-week.json  ->  {"title":"Applications per week","basicChart":{…}}

## Private functions


