#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'MODULE'
API for date/time values.
MODULE

:<<'PUB_FUN'
Returns the current UTC date/time as a struct of display-ready fields:
year, month (name), day, day_suffix, hours_24, hours_12, ampm, minutes,
seconds, and timezone.

Usage: date_struct="$(time__get_date)"
PUB_FUN
time__get_date() {
  __time__get_date__year="$(date -u +%Y)"
  __time__get_date__month_name="$(date -u +%B)"
  __time__get_date__day="$(date -u +%-d)"
  __time__get_date__hours_24="$(date -u +%-H)"
  __time__get_date__minutes="$(date -u +%M)"
  __time__get_date__seconds="$(date -u +%S)"

  @obj \
    '.year' "$__time__get_date__year" \
    '.month' "$__time__get_date__month_name" \
    '.day' "$__time__get_date__day" \
    '.day_suffix' "$(__time__day_suffix "$__time__get_date__day")" \
    '.hours_24' "$__time__get_date__hours_24" \
    '.hours_12' "$(__time__hours_12 "$__time__get_date__hours_24")" \
    '.ampm' "$(__time__ampm "$__time__get_date__hours_24")" \
    '.minutes' "$__time__get_date__minutes" \
    '.seconds' "$__time__get_date__seconds" \
    '.timezone' "UTC"
}

:<<'PUB_FUN'
Returns the current UTC time as an ISO-8601 second-precision timestamp
(2026-08-16T22:03:01Z) -- the machine-readable sibling of time__get_date, for a
value another program reads rather than a human.

Usage: stamp="$(time__utc_timestamp)"
PUB_FUN
time__utc_timestamp() {
  date -u +%Y-%m-%dT%H:%M:%SZ
}

:<<'PUB_FUN'
Returns the current time as whole seconds since the epoch, for measuring an
elapsed duration by subtraction.

Usage: started="$(time__epoch_seconds)"
PUB_FUN
time__epoch_seconds() {
  date -u +%s
}

:<<'PUB_FUN'
Returns the whole seconds since the epoch of <stamp>, a timestamp another
system reported, so a duration it bounds is arithmetic like any other.
Non-zero when <stamp> is no timestamp, so an unreadable one is never read as
the epoch itself.

  time__epoch_of 2026-09-24T23:36:37Z  ->  1790293

Usage: seconds="$(time__epoch_of "$stamp")"
PUB_FUN
time__epoch_of() {
  @defined "$1" || return 1

  date -u -d "$1" +%s 2>/dev/null
}

:<<'PUB_FUN'
Returns the UTC time a number of days before now, as the timestamp
time__utc_timestamp spells, for a window that ends at the present.

  time__utc_timestamp_days_ago 30  ->  2026-08-16T04:19:21Z  (on 2026-09-15T04:19:21Z)

Usage: since="$(time__utc_timestamp_days_ago 30)"
PUB_FUN
time__utc_timestamp_days_ago() {
  __time__utc_timestamp_days_ago__now="$(time__epoch_seconds)"
  __time__utc_timestamp_days_ago__epoch="$((__time__utc_timestamp_days_ago__now - $1 * 86400))"
  date -u -d "@$__time__utc_timestamp_days_ago__epoch" +%Y-%m-%dT%H:%M:%SZ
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

:<<'PUB_FUN'
Prints the wait after one more failure: twice the wait before it, at most
<cap>. A caller starts from its base interval and feeds each answer back in,
so the waits run base, twice, four times, up to the cap, and it resets to the
base itself once an attempt succeeds.

  time__backoff 120 600   -> 240
  time__backoff 480 600   -> 600

args:
  $1  The wait before this failure, in seconds
  $2  The most to wait, in seconds
PUB_FUN
time__backoff() {
  __time__backoff__next=$(($1 * 2))

  if [ "$__time__backoff__next" -gt "$2" ]; then
    printf '%s\n' "$2"
  else
    printf '%s\n' "$__time__backoff__next"
  fi
}
