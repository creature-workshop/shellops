#!/usr/bin/env bats
# Covers lib/time: the display struct carries every field a human-facing date
# needs, the machine timestamps are ISO-8601 and epoch seconds, the duration
# type reads 2h30m as seconds and casts to coarser units, and the suffix, meridiem and
# twelve-hour helpers agree with the calendar.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/time/api.sh"
}

@test "time__get_date: returns a struct with every display field, in UTC" {
  date="$(time__get_date)"
  @get timezone "$date" '.timezone'
  assert_equal "$timezone" "UTC"
  @get year "$date" '.year'
  assert_equal "$year" "$(date -u +%Y)"
  @get month "$date" '.month'
  assert_equal "$month" "$(date -u +%B)"
  for field in day day_suffix hours_24 hours_12 ampm minutes seconds; do
    @get first "$date" ".$field"
    @defined "$first" || fail "field $field is missing"
  done
}

@test "time__get_date: hours_12 and ampm agree with hours_24" {
  date="$(time__get_date)"
  @get hours_24 "$date" '.hours_24'
  @get hours_12 "$date" '.hours_12'
  @get ampm "$date" '.ampm'
  # digit-name-check: allow -- 24 is the hour cycle, not a counter
  if [ "$hours_24" -lt 12 ]; then
    assert_equal "$ampm" "AM"
  else
    assert_equal "$ampm" "PM"
  fi
  # digit-name-check: allow -- 12 is the hour cycle, not a counter
  [ "$hours_12" -ge 1 ] && [ "$hours_12" -le 12 ]
}

@test "time__utc_timestamp: is an ISO-8601 UTC timestamp to the second" {
  run time__utc_timestamp
  assert_success
  [[ "$output" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]
}

@test "time__epoch_seconds: is a whole number that does not go backwards" {
  first="$(time__epoch_seconds)"
  second="$(time__epoch_seconds)"
  [[ "$first" =~ ^[0-9]+$ ]]
  [ "$second" -ge "$first" ]
}

@test "__time__day_suffix: st, nd, rd, th, and th for the teens" {
  assert_equal "$(__time__day_suffix 1)" "st"
  assert_equal "$(__time__day_suffix 2)" "nd"
  assert_equal "$(__time__day_suffix 3)" "rd"
  assert_equal "$(__time__day_suffix 4)" "th"
  assert_equal "$(__time__day_suffix 11)" "th"
  assert_equal "$(__time__day_suffix 12)" "th"
  assert_equal "$(__time__day_suffix 13)" "th"
  assert_equal "$(__time__day_suffix 21)" "st"
  assert_equal "$(__time__day_suffix 22)" "nd"
  assert_equal "$(__time__day_suffix 23)" "rd"
  assert_equal "$(__time__day_suffix 30)" "th"
}

@test "__time__ampm and __time__hours_12: midnight and noon are twelve, the rest wrap" {
  assert_equal "$(__time__ampm 0)" "AM"
  assert_equal "$(__time__ampm 11)" "AM"
  assert_equal "$(__time__ampm 12)" "PM"
  assert_equal "$(__time__ampm 23)" "PM"
  assert_equal "$(__time__hours_12 0)" "12"
  assert_equal "$(__time__hours_12 12)" "12"
  assert_equal "$(__time__hours_12 13)" "1"
  assert_equal "$(__time__hours_12 23)" "11"
}

@test "time__backoff: doubles the wait" {
  run time__backoff 60 600
  assert_success
  assert_output "120"
}

@test "time__backoff: never passes the cap" {
  run time__backoff 480 600
  assert_success
  assert_output "600"

  run time__backoff 600 600
  assert_success
  assert_output "600"
}

@test "@duration: a count of seconds, or hours, minutes and seconds run together, made into seconds" {
  assert_equal "$(@duration 2h30m)" "9000"
  assert_equal "$(@duration 45m)" "2700"
  assert_equal "$(@duration 90s)" "90"
  assert_equal "$(@duration 1h30s)" "3630"
  assert_equal "$(@duration 30)" "30"
  assert_equal "$(@duration)" "0"
}

@test "@duration: anything else fails, naming the type, rather than reading as zero" {
  for spelling in "" 2h30 h 2d 2h-1m -5 1.5; do
    run @duration "$spelling"
    assert_failure
    assert_output --partial "not of type duration"
  done
}

@test "@is_duration: an int of zero or more is one; a negative, a fraction and a duration spelling are not" {
  @is_duration 0
  @is_duration 9000
  run @is_duration -1
  assert_failure
  run @is_duration 4.5
  assert_failure
  run @is_duration '"2h30m"'
  assert_failure
}

@test "time__duration_minutes and time__duration_hours: cast a duration to the coarser unit, the remainder dropped" {
  assert_equal "$(time__duration_minutes "$(@duration 2h30m)")" "150"
  assert_equal "$(time__duration_minutes "$(@duration 90s)")" "1"
  assert_equal "$(time__duration_hours "$(@duration 2h30m)")" "2"
  assert_equal "$(time__duration_hours "$(@duration 45m)")" "0"
}
