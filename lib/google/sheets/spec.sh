#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'PUB_FUN'
A spec is the Sheets API's own object for a chart or a pivot table, kept
in a JSON file beside the caller and passed through, never spelled in a
string. This reads one and refuses a file that is missing or holds
anything but an object.

    google__sheets__spec_file per-week.json  ->  {"title":"Applications per week","basicChart":{…}}
PUB_FUN
google__sheets__spec_file() {
  if [ ! -f "$1" ]; then
    error "sheets: no spec file at $1"
    return 1
  fi
  __google__sheets__spec_file__spec="$(cat "$1")"
  if [ "$(@typeof "$__google__sheets__spec_file__spec" 2> /dev/null)" != object ]; then
    error "sheets: $1 is not a spec; a JSON object is expected"
    return 1
  fi
  printf '%s\n' "$__google__sheets__spec_file__spec"
}
