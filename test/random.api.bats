#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/random/api.sh"
  UUID='^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
}

@test "random__bytes: prints as many byte values as were asked for, each from 0 to 255" {
  values="$(random__bytes 40 | xargs -n1)"
  [ "$(println "$values" | wc -l)" -eq 40 ]
  run grep -v -E '^([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])$' <<< "$values"
  assert_failure
}

@test "random__token: prints 32 hex digits, and a different token each time" {
  first="$(random__token)"
  second="$(random__token)"
  [[ "$first" =~ ^[0-9a-f]{32}$ ]]
  [ "$first" != "$second" ]
}

@test "random__token: prints two hex digits for each byte asked for" {
  [[ "$(random__token 4)" =~ ^[0-9a-f]{8}$ ]]
}

@test "random__uuid: prints a version 4 UUID, and a different one each time" {
  first="$(random__uuid)"
  second="$(random__uuid)"
  [[ "$first" =~ $UUID ]]
  [ "$first" != "$second" ]
}

@test "random__uuid: sets the version and variant bits and keeps every other bit" {
  zeros="$(printf '0 %.0s' $(seq 1 16))"
  ones="$(printf '255 %.0s' $(seq 1 16))"
  [ "$(println "$zeros" | awk -f "$SHELLOPS_DIR/lib/random/uuid.awk")" = "00000000-0000-4000-8000-000000000000" ]
  [ "$(println "$ones" | awk -f "$SHELLOPS_DIR/lib/random/uuid.awk")" = "ffffffff-ffff-4fff-bfff-ffffffffffff" ]
}

@test "random__number: prints a whole number from 0 to 4294967295, and a different one each time" {
  first="$(random__number)"
  second="$(random__number)"
  [[ "$first" =~ ^[0-9]+$ ]]
  [ "$first" -le 4294967295 ]
  [ "$first" != "$second" ]
}

@test "random__number: reads four bytes as one number, the first byte the highest" {
  [ "$(println '0 0 1 0' | awk -f "$SHELLOPS_DIR/lib/random/number.awk")" = 256 ]
  [ "$(println '255 255 255 255' | awk -f "$SHELLOPS_DIR/lib/random/number.awk")" = 4294967295 ]
}

@test "random__number: on a host with no random device, still prints a different number each time" {
  __random__DEVICE="$BATS_TEST_TMPDIR/absent"
  first="$(random__number)"
  second="$(random__number)"
  [[ "$first" =~ ^[0-9]+$ ]]
  [ "$first" != "$second" ]
}

@test "random__token: on a host with no random device, still prints a different token each time" {
  __random__DEVICE="$BATS_TEST_TMPDIR/absent"
  first="$(random__token)"
  second="$(random__token)"
  [[ "$first" =~ ^[0-9a-f]{32}$ ]]
  [ "$first" != "$second" ]
}

@test "random__uuid: on a host with no random device, still prints a version 4 UUID" {
  __random__DEVICE="$BATS_TEST_TMPDIR/absent"
  [[ "$(random__uuid)" =~ $UUID ]]
}
