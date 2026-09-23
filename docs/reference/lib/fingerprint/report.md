# lib/fingerprint/report.sh (fragment)

Folding the pending declarations into a report: one line per name, each name
once per process, carrying the marker of whichever chain resolved to it.

## Public functions

### `fingerprint__report`

Prints the fingerprint of every secret declared and not yet reported, one line
per variable name, and appends the same lines to FINGERPRINT_OUT.

Usage: fingerprint__report

### `fingerprint__mode`

Prints how a declaration is reported in this process: "deferred" when a caller
reports declarations itself, "live" when each one reports as it is made, and
"off" when nothing will read them.

## Private functions

- `__fingerprint__pending`
- `__fingerprint__reported`
- `__fingerprint__empty_report`
- `__fingerprint__marked`
- `__fingerprint__fold_marked`
- `__fingerprint__fold_chain`
- `__fingerprint__fold_name`
- `__fingerprint__record`
- `__fingerprint__said`
- `__fingerprint__name_says`
- `__fingerprint__chain_falls_back`
- `__fingerprint__marker`
- `__fingerprint__name_marked`

## Constants and variables

### `__fingerprint__PENDING` (private constant)

The chains awaiting a report. Materialized on first use so a process that
never reports pays nothing, and kept across a re-import, since a second module
asking for this one re-sources it.

### `__fingerprint__REPORTED` (private constant)

The names this process has already reported, kept the same way.

