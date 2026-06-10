#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
API for date/time values.
DOC

:<<'DOC'
Returns the current UTC date/time as a struct of display-ready fields:
year, month (name), day, day_suffix, hours_24, hours_12, ampm, minutes,
seconds, and timezone.

Usage: date_struct="$(time_get_date)"
DOC
time_get_date() {
  __time_get_date__year="$(date -u +%Y)"
  __time_get_date__month_name="$(date -u +%B)"
  __time_get_date__day="$(date -u +%-d)"
  __time_get_date__hours_24="$(date -u +%-H)"
  __time_get_date__minutes="$(date -u +%M)"
  __time_get_date__seconds="$(date -u +%S)"

  @obj \
    '.year' "$__time_get_date__year" \
    '.month' "$__time_get_date__month_name" \
    '.day' "$__time_get_date__day" \
    '.day_suffix' "$(__time__day_suffix "$__time_get_date__day")" \
    '.hours_24' "$__time_get_date__hours_24" \
    '.hours_12' "$(__time__hours_12 "$__time_get_date__hours_24")" \
    '.ampm' "$(__time__ampm "$__time_get_date__hours_24")" \
    '.minutes' "$__time_get_date__minutes" \
    '.seconds' "$__time_get_date__seconds" \
    '.timezone' "UTC"
}

__time__day_suffix() {
  __time__day_suffix__day="$1"

  if [ "$__time__day_suffix__day" -ge 11 ] && [ "$__time__day_suffix__day" -le 13 ]; then
    echo "th"
    return 0
  fi

  case $((__time__day_suffix__day % 10)) in
    1) echo "st" ;;
    2) echo "nd" ;;
    3) echo "rd" ;;
    *) echo "th" ;;
  esac
}

__time__ampm() {
  if [ "$1" -lt 12 ]; then
    echo "AM"
  else
    echo "PM"
  fi
}

__time__hours_12() {
  __time__hours_12__hours="$(($1 % 12))"
  if [ "$__time__hours_12__hours" -eq 0 ]; then
    __time__hours_12__hours=12
  fi

  echo "$__time__hours_12__hours"
}
