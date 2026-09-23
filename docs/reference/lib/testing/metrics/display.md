# lib/testing/metrics/display.sh (fragment)

The one spelling of the rollout numbers, shared by the terminal report and the
summary comment so the two cannot disagree about what "n/a" means.

Arithmetic stays in integers: tenths of a percent and whole minutes are all the
precision any of this deserves.

## Public functions

### `testing__metrics__ratio_display`

A selected-of-total ratio as a percentage to one decimal place, or "n/a" when
nothing was counted.

  $1 selected count   $2 total count

Usage: testing__metrics__ratio_display "$selected" "$total"

### `testing__metrics__minutes_display`

A second count as whole minutes, or "n/a" when there is no count.

  $1 seconds

Usage: testing__metrics__minutes_display "$seconds"

### `testing__metrics__streak_display`

The confidence line: the streak of test runs without escaped failures, against
the gate's threshold, and what the streak runs from: the last escape, or none
recorded. Runs that widen to the full suite are filtered from the streak, so
the count names the narrowed and inert runs.

  testing__metrics__streak_display 16 2026-09-05T22:16:00Z 20
  ->  16 of 20 narrowed & inert runs in a row without missed failures since the escape at 2026-09-05T22:16:00Z

  testing__metrics__streak_display 3 "" 20
  ->  3 of 20 narrowed & inert runs in a row without missed failures, no escape recorded

  $1 clean streak   $2 last escape's start time, or nothing   $3 the gate's count

Usage: testing__metrics__streak_display "$streak" "$last_escape_at" "$goal"

## Private functions


