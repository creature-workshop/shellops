# lib/coverage/api.sh (module)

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

## Public functions

### `coverage__percent`

Prints a report's covered percent to two decimals. A report with nothing to
cover is fully covered, so it prints 100.00.

  coverage__percent "$report"  ->  88.89

### `coverage__metric`

Prints a report's metric name.

  coverage__metric "$report"  ->  regions

### `coverage__summary_line`

Prints the summary line a CI coverage regex reads (`^Total coverage: N.NN%`),
naming the metric so a reader knows lines from regions.

  coverage__summary_line "$report"  ->  Total coverage: 88.89% (regions)

### `coverage__meets_threshold`

Prints true when a percent is at or above a threshold, false otherwise.

args:
  $1  The measured percent
  $2  The threshold percent

| Argument | Meaning |
| --- | --- |
| `$1` | The measured percent |
| `$2` | The threshold percent |

### `coverage__threshold_for`

Prints the threshold that applies to a report, read from the thresholds struct by
the report's metric, or null when that metric has no threshold.

args:
  $1  The report
  $2  The thresholds struct

| Argument | Meaning |
| --- | --- |
| `$1` | The report |
| `$2` | The thresholds struct |

### `coverage__gate`

Prints a report's summary line, then returns 1 with an error naming both numbers
when the report's metric has a threshold and the percent is below it. A metric
with no threshold reports and passes; a threshold that is not a number is an
error, never a pass.

args:
  $1  The report
  $2  The thresholds struct

| Argument | Meaning |
| --- | --- |
| `$1` | The report |
| `$2` | The thresholds struct |

## Private functions

- `__coverage__awk`
- `__coverage__is_number`

