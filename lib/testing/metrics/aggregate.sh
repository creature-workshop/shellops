#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'FRAGMENT'
Reading a directory of records and aggregating them into the rollout numbers.
FRAGMENT

__testing__metrics__ROLLUP="$SHELLOPS_DIR/lib/testing/metrics/rollup.jq"

:<<'PUB_FUN'
The records in the metrics directory, as a struct array, oldest first. A file
that does not parse or that the schema rejects is skipped with a warning rather
than poisoning the aggregate. Yields an empty array when the directory is absent.

Usage: testing_metrics_records
PUB_FUN
testing_metrics_records() {
  __testing__metrics__records__testing_metrics__records__dir="$(testing_metrics_dir)"
  if [ ! -d "$__testing__metrics__records__testing_metrics__records__dir" ]; then
    @arr
    return 0
  fi

  __testing__metrics__records__testing_metrics__records__files="$(__testing__metrics__record_files \
    "$__testing__metrics__records__testing_metrics__records__dir")"
  @reduce __testing__metrics__absorb_record \
    "$(@split "$__testing__metrics__records__testing_metrics__records__files")" \
    "$(@arr)"
}

:<<'PUB_FUN'
The newest record's file in the metrics directory, or nothing when there is
none. Names sort chronologically, so the newest is the last.

Usage: testing_metrics_latest_record_file
PUB_FUN
testing_metrics_latest_record_file() {
  __testing__metrics__latest_record_file__testing_metrics__latest_record_file__dir="$(testing_metrics_dir)"
  if [ ! -d "$__testing__metrics__latest_record_file__testing_metrics__latest_record_file__dir" ]; then
    return 0
  fi
  __testing__metrics__record_files "$__testing__metrics__latest_record_file__testing_metrics__latest_record_file__dir" \
    | tail -n 1
}

:<<'FUN'
The record files in <dir>, one path per line, sorted by name (which sorts them
by run start). No records is no output.

  $1 dir
FUN
__testing__metrics__record_files() {
  (
    cd "$1" 2>/dev/null || exit 0
    set +f
    for __testing__metrics__record_files__f in *.json; do
      [ -f "$__testing__metrics__record_files__f" ] && printf '%s/%s\n' "$1" "$__testing__metrics__record_files__f"
    done
  ) | sort
  # A directory holding no *.json is a clean empty result, not a failure: the
  # unmatched glob's [ -f ] test would otherwise leak rc=1 to a `set -e` caller.
  return 0
}

:<<'FUN'
@reduce callback: appends one record file's contents, skipping what it cannot
trust.

  $1 accumulator (records)   $2 file path (wrapped)
FUN
__testing__metrics__absorb_record() {
  __testing__metrics__absorb_record__file="$(@unwrap "$2")"
  __testing__metrics__absorb_record__json="$(__testing__metrics__read \
    "$__testing__metrics__absorb_record__file")" || {
    warn "testing/metrics: skipping unreadable record $__testing__metrics__absorb_record__file"
    echo "$1"
    return 0
  }

  @push "$1" "$__testing__metrics__absorb_record__json"
}

:<<'PUB_FUN'
Aggregates records into the rollout numbers: how many runs, how narrow the
narrowed ones were, and how much wall clock that bought against the full-suite
runs recorded beside them.

  records  [<record>, ...]

selection_ratio is null until a narrowed run exists, and seconds_saved until a
full-suite run exists to compare against -- an unmeasured quantity reads as
unmeasured, never as zero.

Usage: testing_metrics_rollup "$(testing_metrics_records)"
PUB_FUN
testing_metrics_rollup() {
  @jq "$__testing__metrics__ROLLUP" "$1"
}
