# lib/testing/metrics/aggregate.sh (fragment)

Reading a directory of records and aggregating them into the rollout numbers.

## Public functions

### `testing__metrics__records`

The records in the metrics directory, as a struct array, oldest first. A file
that does not parse or that the schema rejects is skipped with a warning rather
than poisoning the aggregate. Yields an empty array when the directory is absent.

Usage: testing__metrics__records

### `testing__metrics__latest_record_file`

The newest record's file in the metrics directory, or nothing when there is
none. Names sort chronologically, so the newest is the last.

Usage: testing__metrics__latest_record_file

### `testing__metrics__rollup`

Aggregates records into the rollout numbers: how many runs, how narrow the
narrowed ones were, and how much wall clock that bought against the full-suite
runs recorded beside them.

  records  [<record>, ...]

selection_ratio is null until a narrowed run exists, and seconds_saved until a
full-suite run exists to compare against -- an unmeasured quantity reads as
unmeasured, never as zero.

Usage: testing__metrics__rollup "$(testing__metrics__records)"

## Private functions

- `__testing__metrics__record_files`
- `__testing__metrics__absorb_record`

