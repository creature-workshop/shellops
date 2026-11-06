#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/profile/_measure.sh" \
  "$SHELLOPS_DIR/lib/profile/columns.sh" \
  "$SHELLOPS_DIR/lib/tui/api.sh"

: <<'MODULE'
The profile report on the terminal: one table per profiler, a row per
command and measure, with the base column, the head column and the
difference between them.
MODULE

: <<'PUB_FUN'
Prints the report as tables, one per profiler: a row per command and
measure with the base, the head and the difference. <base> may be empty, in
which case only the head column is filled.

  $1  Base measurements (may be empty)   $2  Head measurements
PUB_FUN
profile__print_tables() {
  @foreach __profile__tables__table "$(@keys "$2")" "$1" "$2"
}

: <<'FUN'
@foreach callback: the table of the wrapped <profiler>.

  $1  The profiler, wrapped   $2  Base   $3  Head
FUN
__profile__tables__table() {
  __profile__tables__table__name="$(@unwrap "$1")"
  tui__rule 4
  tui__row "$__profile__tables__table__name" measure base head delta
  tui__rule 4
  @foreachi __profile__tables__rows "$(@get "$3" "$__profile__tables__table__name")" "$(@get "$2" "$__profile__tables__table__name" "$(@arr)")"
  tui__rule 4
}

: <<'FUN'
@foreachi callback: one table row per measure of the head row <row> at
<index>, against the base row at the same index when there is one.

  $1  Head row   $2  Index   $3  Base rows
FUN
__profile__tables__rows() {
  @foreach __profile__tables__row "$(@keys "$1")" "$1" "$2" "$3"
}

: <<'FUN'
@foreach callback: one table row for the wrapped <measure> of the head row.

  $1  The measure, wrapped   $2  Head row   $3  Index   $4  Base rows
FUN
__profile__tables__row() {
  __profile__tables__row__measure="$(@unwrap "$1")"
  if @is_false "$(profile__is_measure "$__profile__tables__row__measure")"; then
    return 0
  fi
  __profile__tables__row__base="$(@get "$4" ".[$3].\"$__profile__tables__row__measure\"" '')"
  __profile__tables__row__head="$(@get "$2" "$__profile__tables__row__measure")"
  tui__row \
    "ops $(@get "$2" '.command')" \
    "$__profile__tables__row__measure" \
    "${__profile__tables__row__base:--}" \
    "$__profile__tables__row__head" \
    "$(profile__delta "$__profile__tables__row__base" "$__profile__tables__row__head")"
}
