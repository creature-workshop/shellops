#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh" \
  "$SHELLOPS_DIR/lib/time/api.sh"

:<<'FRAGMENT'
What a run observes about itself: when it began, and one row per suite it
dispatched. The caller holds those values and hands them to
testing_metrics_emit; nothing here is remembered between calls.
FRAGMENT

:<<'PUB_FUN'
The run context a record is stamped with: when the run began, both as the epoch
seconds durations are measured against and as the timestamp the record carries.

Usage: run="$(testing_metrics_begin)"
PUB_FUN
testing_metrics_begin() {
  @obj \
    '.started' "$(time_epoch_seconds)" \
    '.started_at' "$(time_utc_timestamp)"
}

:<<'FUN'
Seconds elapsed since <epoch_start>, floored at 0 so a clock that stepped
backwards yields a duration rather than a negative one.

  $1 epoch start
FUN
__testing__metrics__elapsed() {
  __testing__metrics__elapsed__now="$(time_epoch_seconds)"
  __testing__metrics__elapsed__seconds=$((__testing__metrics__elapsed__now - $1))
  if [ "$__testing__metrics__elapsed__seconds" -lt 0 ]; then
    __testing__metrics__elapsed__seconds=0
  fi
  printf '%s\n' "$__testing__metrics__elapsed__seconds"
}

:<<'PUB_FUN'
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
PUB_FUN
testing_metrics_suite_row() {
  @patch \
    "$(@obj \
      '.suite' "$1" \
      '.runner' "$2" \
      '.selected' "$(__testing__metrics__count "$3")" \
      '.total' "$(__testing__metrics__count "$4")" \
      '.duration_seconds' "$(__testing__metrics__elapsed "$5")" \
      '.status' "$6"
    )" \
    '.tests' "$7"
}

:<<'FUN'
A count as a struct number, or null when the caller had nothing to count.

  $1 count or ""
FUN
__testing__metrics__count() {
  printf '%s\n' "${1:-$(@null)}"
}

:<<'PUB_FUN'
The test files a suite runs in full, as a count -- the denominator the selected
count is a fraction of. Empty for a suite with no root, whose runner counts
something other than files.

  $1 suite config (effective)

Usage: testing_metrics_suite_total "$suite_cfg"
PUB_FUN
testing_metrics_suite_total() {
  __testing__metrics__suite_total__testing_metrics__suite_total__root="$(@get "$1" '.root')"
  if ! @defined "$__testing__metrics__suite_total__testing_metrics__suite_total__root"; then
    return 0
  fi

  @len "$(testing_glob_files \
    "$(@arr "$__testing__metrics__suite_total__testing_metrics__suite_total__root")" \
    "$(testing_suite_patterns "$1" '.glob')" \
    "$(testing_suite_patterns "$1" '.exclude')"
  )"
}
