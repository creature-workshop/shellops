# lib/testing/metrics/observation.sh (fragment)

What a run observes about itself: when it began, and one row per suite it
dispatched. The caller holds those values and hands them to
testing_metrics_emit; nothing here is remembered between calls.

## Public functions

### `testing_metrics_begin`

The run context a record is stamped with: when the run began, both as the epoch
seconds durations are measured against and as the timestamp the record carries.

Usage: run="$(testing_metrics_begin)"

### `testing_metrics_suite_row`

One suite's share of the run, as the row the record carries. Built once the
suite has finished, so its duration and status are known.

  suite         the suite name
  runner        the runner that executed it
  selected      test files run, or "" when the runner has no file-level layout
  total         test files the suite has in full, or "" as above
  epoch_start   when this suite started (from time_epoch_seconds)
  status        "passed" or "failed"
  tests         the selected files (struct array), or "" for a full-suite run

Usage: testing_metrics_suite_row unit bats 3 41 "$started" passed "$files"

### `testing_metrics_suite_total`

The test files a suite runs in full, as a count -- the denominator the selected
count is a fraction of. Empty for a suite with no root, whose runner counts
something other than files.

  $1 suite config (effective)

Usage: testing_metrics_suite_total "$suite_cfg"

## Private functions

- `__testing__metrics__elapsed`
- `__testing__metrics__count`

