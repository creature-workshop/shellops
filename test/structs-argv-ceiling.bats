#!/usr/bin/env bats

# @set, @obj and @push on a value larger than one command argument may be.

setup() {
  load helpers/json_setup.bash

  TMPDIR="$BATS_TEST_TMPDIR/spill"
  export TMPDIR
  mkdir -p "$TMPDIR"

  # 40000 six-digit numbers: about 270 KB, twice the 128 KB argument cap.
  BIG_JSON="$(jq -cn '[range(100000; 140000)]')"
  BIG_TEXT="$(jq -rn '[range(100000; 140000) | "row \(.)"] | join(", ")')"
}

@test "__structs__fits_argv: a value of exactly the safe length fits" {
  value="$(printf "%${__structs__ARGV_SAFE_CHARS}s" '')"
  run __structs__fits_argv "$value"
  assert_success
}

@test "__structs__fits_argv: a value one character over the safe length does not fit" {
  value="$(printf "%$((__structs__ARGV_SAFE_CHARS + 1))s" '')"
  run __structs__fits_argv "$value"
  assert_failure
}

@test "__structs__fits_argv: a value of the safe length in four-byte characters still execs" {
  [ "$(uname -s)" = Linux ] || skip "only Linux caps a single argument"
  value="$(jq -rn --argjson n "$__structs__ARGV_SAFE_CHARS" '"\ud83d\ude00" * $n')"
  run jq -n --arg v "$value" '$v | length'
  assert_success
  assert_output "$__structs__ARGV_SAFE_CHARS"
}

@test "@set: a JSON value over the argument cap is set whole" {
  result="$(@set '{"kept":1}' '.rows' "$BIG_JSON")"
  assert_equal "$(printf '%s\n' "$result" | jq -c '[.kept, (.rows | length), .rows[0], .rows[-1]]')" '[1,40000,100000,139999]'
}

@test "@set: a plain string over the argument cap stays a string, byte for byte" {
  result="$(@set '{}' '.text' "$BIG_TEXT")"
  assert_equal "$(printf '%s\n' "$result" | jq -r '.text')" "$BIG_TEXT"
}

@test "@set: an oversized value and a small one land in the same call" {
  result="$(@set '{}' '.name' alice '.rows' "$BIG_JSON" '.count' 3)"
  assert_equal "$(printf '%s\n' "$result" | jq -c '[.name, (.rows | length), .count]')" '["alice",40000,3]'
}

@test "@obj: a JSON value over the argument cap is set whole" {
  result="$(@obj '.values' "$BIG_JSON")"
  assert_equal "$(printf '%s\n' "$result" | jq -c '.values | length')" 40000
}

@test "@push: a JSON value over the argument cap is appended as one element" {
  result="$(@push '[0]' '.' "$BIG_JSON" '"tail"')"
  assert_equal "$(printf '%s\n' "$result" | jq -c '[length, (.[1] | length), .[2]]')" '[3,40000,"tail"]'
}

@test "@push: a plain string over the argument cap is appended as a string" {
  result="$(@push '[]' "$BIG_TEXT")"
  assert_equal "$(printf '%s\n' "$result" | jq -r '.[0]')" "$BIG_TEXT"
}

@test "@set: leaves no spill file behind after an oversized value" {
  @set '{}' '.rows' "$BIG_JSON" >/dev/null
  assert_equal "$(find "$TMPDIR" -mindepth 1 | wc -l | tr -d ' ')" 0
}

@test "@set: leaves no spill file behind when a later path is refused" {
  run @set '{"n":1}' '.rows' "$BIG_JSON" '.n.child' 2
  assert_failure
  assert_equal "$(find "$TMPDIR" -mindepth 1 | wc -l | tr -d ' ')" 0
}
