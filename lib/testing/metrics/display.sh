#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
The one spelling of the rollout numbers, shared by the terminal report and the
summary comment so the two cannot disagree about what "n/a" means.

Arithmetic stays in integers: tenths of a percent and whole minutes are all the
precision any of this deserves.
DOC

:<<'DOC'
A selected-of-total ratio as a percentage to one decimal place, or "n/a" when
nothing was counted.

  $1 selected count   $2 total count

Usage: testing_metrics_ratio_display "$selected" "$total"
DOC
testing_metrics_ratio_display() {
  if ! @defined "$1" || ! @defined "$2" || [ "$2" -eq 0 ]; then
    printf 'n/a\n'
    return 0
  fi

  __testing_metrics__ratio_display__tenths=$(( $1 * 1000 / $2 ))
  printf '%s.%s%%\n' \
    "$((__testing_metrics__ratio_display__tenths / 10))" \
    "$((__testing_metrics__ratio_display__tenths % 10))"
}

:<<'DOC'
A second count as whole minutes, or "n/a" when there is no count.

  $1 seconds

Usage: testing_metrics_minutes_display "$seconds"
DOC
testing_metrics_minutes_display() {
  if ! @defined "$1"; then
    printf 'n/a\n'
    return 0
  fi
  printf '%sm\n' "$(( ($1 + 30) / 60 ))"
}

:<<'DOC'
The clean narrowed streak against the count the phase gate asks for, with
what the streak runs from: the last would-be escape, or none recorded.

  testing_metrics_streak_display 16 2026-09-05T22:16:00Z 20
  ->  16 of 20 since the escape at 2026-09-05T22:16:00Z

  testing_metrics_streak_display 3 "" 20
  ->  3 of 20, no escape recorded

  $1 clean streak   $2 last escape's start time, or nothing   $3 the gate's count

Usage: testing_metrics_streak_display "$streak" "$last_escape_at" "$goal"
DOC
testing_metrics_streak_display() {
  if ! @defined "$2" || [ "$2" = null ]; then
    printf '%s of %s, no escape recorded\n' "$1" "$3"
    return 0
  fi
  printf '%s of %s since the escape at %s\n' "$1" "$3" "$2"
}
