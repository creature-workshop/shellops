#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Coverage reports and gates, independent of any language or tool.

A coverage runner (a TIA runner with a coverage_summary role) normalizes what
its tool measured into one report shape, and everything here works on that
shape alone:

  {
    "metric": "regions",
    "files": {
      "src/lib.rs": {"covered": 8, "total": 9, "suite": "unit", "runner": "llvm_cov"}
    },
    "totals": {"covered": 8, "total": 9}
  }

`metric` names what the counts count (lines, regions). Every file entry is
attributed to the suite and runner that measured it, so a report assembled from
several runs can say where each number came from. Paths are workspace-relative.

Thresholds are keyed by metric, never by runner: a threshold is a statement
about the code ("90 percent of regions"), and any run measuring that metric must
meet it. A metric with no threshold is informational.

  coverage__gate "$report" "$(@obj '.regions' 90)"
  # Total coverage: 88.89% (regions)
  # ERROR: Coverage 88.89% (regions) is below the 90% threshold
MODULE

__coverage__DIR="$SHELLOPS_DIR/lib/coverage"

: <<'FUN'
Runs one of this module's awk programs by name, with the -v assignments that
follow it. The programs read no input; each answers from its variables in BEGIN.

  __coverage__awk percent -v covered=8 -v total=9  ->  88.89
FUN
__coverage__awk() {
  __coverage__awk__program="$1"
  shift
  awk "$@" -f "$__coverage__DIR/$__coverage__awk__program.awk"
}

: <<'PUB_FUN'
Prints a report's covered percent to two decimals. A report with nothing to
cover is fully covered, so it prints 100.00.

  coverage__percent "$report"  ->  88.89
PUB_FUN
coverage__percent() {
  @get __coverage__percent__covered "$1" '.totals.covered' 0
  @get __coverage__percent__total "$1" '.totals.total' 0

  __coverage__awk percent \
    -v covered="$__coverage__percent__covered" \
    -v total="$__coverage__percent__total"
}

: <<'PUB_FUN'
Prints a report's metric name.

  coverage__metric "$report"  ->  regions
PUB_FUN
coverage__metric() {
  @get __coverage__metric__out "$1" '.metric'
  println "$__coverage__metric__out"
}

: <<'PUB_FUN'
Prints the summary line a CI coverage regex reads (`^Total coverage: N.NN%`),
naming the metric so a reader knows lines from regions.

  coverage__summary_line "$report"  ->  Total coverage: 88.89% (regions)
PUB_FUN
coverage__summary_line() {
  printf 'Total coverage: %s%% (%s)\n' "$(coverage__percent "$1")" "$(coverage__metric "$1")"
}

: <<'PUB_FUN'
Prints true when a percent is at or above a threshold, false otherwise.

args:
  $1  The measured percent
  $2  The threshold percent
PUB_FUN
coverage__meets_threshold() {
  @succeeds __coverage__meets_threshold__out __coverage__awk meets_threshold -v percent="$1" -v threshold="$2"
  println "$__coverage__meets_threshold__out"
}

: <<'FUN'
Prints true when a value is a number a threshold can be, digits with an optional
fraction, false otherwise. A threshold that is not a number would compare as
zero and wave everything through, so the gate refuses it instead.

args:
  $1  The value
FUN
__coverage__is_number() {
  @succeeds __coverage__is_number__out __coverage__awk is_number -v value="$1"
  println "$__coverage__is_number__out"
}

: <<'PUB_FUN'
Prints the threshold that applies to a report, read from the thresholds struct by
the report's metric, or null when that metric has no threshold.

args:
  $1  The report
  $2  The thresholds struct
PUB_FUN
coverage__threshold_for() {
  @get __coverage__threshold_for__out "$2" ".\"$(coverage__metric "$1")\""
  println "$__coverage__threshold_for__out"
}

: <<'PUB_FUN'
Prints a report's summary line, then returns 1 with an error naming both numbers
when the report's metric has a threshold and the percent is below it. A metric
with no threshold reports and passes; a threshold that is not a number is an
error, never a pass.

args:
  $1  The report
  $2  The thresholds struct
PUB_FUN
coverage__gate() {
  __coverage__gate__percent="$(coverage__percent "$1")"
  __coverage__gate__threshold="$(coverage__threshold_for "$1" "$2")"

  coverage__summary_line "$1"

  if ! @defined "$__coverage__gate__threshold"; then
    return 0
  fi
  if [ "$(__coverage__is_number "$__coverage__gate__threshold")" != true ]; then
    error "Threshold for $(coverage__metric "$1") is not a number: $__coverage__gate__threshold"
    return 1
  fi
  if [ "$(coverage__meets_threshold "$__coverage__gate__percent" "$__coverage__gate__threshold")" = true ]; then
    return 0
  fi

  error "Coverage $__coverage__gate__percent% ($(coverage__metric "$1")) is below the $__coverage__gate__threshold% threshold"
  return 1
}

: <<'PUB_FUN'
Prints one file's entry of a report: what was covered out of what could be,
attributed to the suite and runner that measured it. A runner building its
report with structs puts these under the file's path, as lib/coverage/jq's
file_entry does for one built with jq.

  coverage__file_entry 8 9 unit python  ->  {"covered":8,"total":9,"suite":"unit","runner":"python"}
PUB_FUN
coverage__file_entry() {
  @obj \
    '.covered' "$1" \
    '.total' "$2" \
    '.suite' "$3" \
    '.runner' "$4"
}

: <<'PUB_FUN'
Prints a report: the metric the counts count, the files object of entries
keyed by workspace-relative path, and the workspace totals. The structs twin
of lib/coverage/jq's report.

  coverage__report lines "$files" 10 12
    ->  {"metric":"lines","files":{...},"totals":{"covered":10,"total":12}}
PUB_FUN
coverage__report() {
  @obj \
    '.metric' "$1" \
    '.files' "$2" \
    '.totals' "$(@obj '.covered' "$3" '.total' "$4")"
}
