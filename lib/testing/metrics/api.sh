#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/testing/metrics/schema.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/location.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/observation.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/record.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/verdict.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/aggregate.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/collect.sh" \
  "$SHELLOPS_DIR/lib/testing/metrics/display.sh"

:<<'DOC'
Per-run evidence for impact-based test selection.

Selection is a bet: that running fewer tests keeps finding the same failures.
Nothing in a job log settles that bet, so every run writes one record --
what it was allowed to select, what it ran, and how long that took -- the
escape check adds its verdict once the full suite has finished, and the
scorecard aggregates the records into the rollout numbers the promotion gates
read (planning/docs/test-selection.md).

Records are written whether or not label-driven dispatch is enabled, because the
evidence has to exist before the decision to switch selection on, not after it.

  testing_metrics_begin                     the run context a record is stamped with
  testing_metrics_suite_row                 one suite's share of the run
  testing_metrics_emit                      write the record, echoing its path
  testing_metrics_record_verdict            put the escape check's verdict on a record
  testing_metrics_records                   read a directory's records
  testing_metrics_latest_record_file        the newest record's file
  testing_metrics_collect                   copy in the merged reviews' records
  testing_metrics_rollup                    aggregate records into rollout numbers

Nothing here holds state between calls: a run's observations are values its
caller collects and hands to testing_metrics_emit, so two runs in one shell
cannot see each other's.
DOC
