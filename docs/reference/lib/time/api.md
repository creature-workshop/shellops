# lib/time/api.sh (module)

API for date/time values.

## Public functions

### `time__get_date`

Returns the current UTC date/time as a struct of display-ready fields:
year, month (name), day, day_suffix, hours_24, hours_12, ampm, minutes,
seconds, and timezone.

Usage: date_struct="$(time__get_date)"

### `time__utc_timestamp`

Returns the current UTC time as an ISO-8601 second-precision timestamp
(2026-08-16T22:03:01Z) -- the machine-readable sibling of time__get_date, for a
value another program reads rather than a human.

Usage: stamp="$(time__utc_timestamp)"

### `time__epoch_seconds`

Returns the current time as whole seconds since the epoch, for measuring an
elapsed duration by subtraction.

Usage: started="$(time__epoch_seconds)"

### `time__utc_timestamp_days_ago`

Returns the UTC time a number of days before now, as the timestamp
time__utc_timestamp spells, for a window that ends at the present.

  time__utc_timestamp_days_ago 30  ->  2026-08-16T04:19:21Z  (on 2026-09-15T04:19:21Z)

Usage: since="$(time__utc_timestamp_days_ago 30)"

### `time__backoff`

Prints the wait after one more failure: twice the wait before it, at most
<cap>. A caller starts from its base interval and feeds each answer back in,
so the waits run base, twice, four times, up to the cap, and it resets to the
base itself once an attempt succeeds.

  time__backoff 120 600   -> 240
  time__backoff 480 600   -> 600

args:
  $1  The wait before this failure, in seconds
  $2  The most to wait, in seconds

| Argument | Meaning |
| --- | --- |
| `$1` | The wait before this failure, in seconds |
| `$2` | The most to wait, in seconds |

## Private functions

- `__time__day_suffix`
- `__time__ampm`
- `__time__hours_12`

