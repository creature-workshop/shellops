#!/usr/bin/env bats

# @set, @obj and @push on a value larger than one command argument may be.

setup() {
  load helpers/json_setup.bash

  TMPDIR="$BATS_TEST_TMPDIR/spill"
  export TMPDIR
  mkdir -p "$TMPDIR"

  # 40000 six-digit numbers: about 270 KB, twice the 128 KB argument cap.
  BIG_JSON="[$(seq 100000 139999 | paste -sd, -)]"
  BIG_TEXT="$(seq 100000 139999 | sed 's/^/row /' | paste -sd, - | sed 's/,/, /g')"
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
  @set result '{"kept":1}' '.rows' "$BIG_JSON"
  assert_equal "$(json_at "$result" .kept)" 1
  assert_equal "$(count_at "$result" .rows)" 40000
  assert_equal "$(json_at "$result" '.rows[0]')" 100000
  assert_equal "$(json_at "$result" '.rows[39999]')" 139999
}

@test "@set: a plain string over the argument cap stays a string, byte for byte" {
  @set result '{}' '.text' "$BIG_TEXT"
  assert_equal "$(text_at "$result" .text)" "$BIG_TEXT"
}

@test "@set: an oversized value and a small one land in the same call" {
  @set result '{}' '.name' alice '.rows' "$BIG_JSON" '.count' 3
  assert_equal "$(shaped "$result" name .name count .count)" '{"name":"alice","count":3}'
  assert_equal "$(count_at "$result" .rows)" 40000
}

@test "@obj: a JSON value over the argument cap is set whole" {
  @obj result '.values' "$BIG_JSON"
  assert_equal "$(count_at "$result" .values)" 40000
}

@test "@push: a JSON value over the argument cap is appended as one element" {
  @push result '[0]' '.' "$BIG_JSON" '"tail"'
  assert_equal "$(count_at "$result")" 3
  assert_equal "$(count_at "$result" '.[1]')" 40000
  assert_equal "$(json_at "$result" '.[2]')" '"tail"'
}

@test "@push: a plain string over the argument cap is appended as a string" {
  @push result '[]' "$BIG_TEXT"
  assert_equal "$(text_at "$result" '.[0]')" "$BIG_TEXT"
}

@test "@set: leaves no spill file behind after an oversized value" {
  @set at_out '{}' '.rows' "$BIG_JSON"
  assert_equal "$(find "$TMPDIR" -mindepth 1 | wc -l | tr -d ' ')" 0
}

@test "@set: leaves no spill file behind when a later path is refused" {
  run printing @set '{"n":1}' '.rows' "$BIG_JSON" '.n.child' 2
  assert_failure
  assert_equal "$(find "$TMPDIR" -mindepth 1 | wc -l | tr -d ' ')" 0
}
