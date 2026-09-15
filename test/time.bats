#!/usr/bin/env bats

# Date/time values (lib/time/api.sh).

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/time/api.sh"
}

# Seconds from the timestamp $1 to now.
seconds_since() {
  echo "$(( $(time_epoch_seconds) - $(date -u -d "$1" +%s) ))"
}

@test "time_utc_timestamp_days_ago: the given days before now, spelled as time_utc_timestamp spells" {
  stamp="$(time_utc_timestamp_days_ago 30)"

  assert_regex "$stamp" '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
  elapsed="$(seconds_since "$stamp")"
  assert [ "$elapsed" -ge $((30 * 86400)) ]
  assert [ "$elapsed" -le $((30 * 86400 + 5)) ]
}

@test "time_utc_timestamp_days_ago: zero days is now" {
  elapsed="$(seconds_since "$(time_utc_timestamp_days_ago 0)")"

  assert [ "$elapsed" -ge 0 ]
  assert [ "$elapsed" -le 5 ]
}
