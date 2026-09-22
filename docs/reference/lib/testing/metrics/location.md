# lib/testing/metrics/location.sh (fragment)

Where a run's record lives: the directory it is written to and read from, and
the filename that puts a directory of them in run order.

## Public functions

### `testing__metrics__dir`

The directory records are written to and read from. Defaults under .ops, the
project-root home for what shellops generates rather than what a human edits.
TESTING_METRICS_DIR points it somewhere else -- a CI artifact path, or a scratch
dir a maintainer drops downloaded records into for a longer-range rollup.

Usage: testing__metrics__dir

## Private functions

- `__testing__metrics__filename`
- `__testing__metrics__run_id`

## Constants and variables

### `__testing__metrics__DIR_NAME` (private constant)

The name of the directory records live in, by which a record is recognised
wherever a job's tree put that directory.

