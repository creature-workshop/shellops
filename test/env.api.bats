#!/usr/bin/env bats
# shellcheck disable=SC2317
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/env/api.sh"
}

@test "env__require: succeeds quietly when every variable is set" {
  export ALPHA="a" BETA="b"

  run env__require ALPHA BETA
  assert_success
  assert_output ""
}

@test "env__require: names every missing variable" {
  export ALPHA="a"
  unset BETA GAMMA 2>/dev/null || true

  run env__require ALPHA BETA GAMMA
  assert_failure
  assert_output --partial "BETA is not set"
  assert_output --partial "GAMMA is not set"
  refute_output --partial "ALPHA"
}

@test "env__require: treats an empty value as missing" {
  export ALPHA=""

  run env__require ALPHA
  assert_failure
  assert_output --partial "ALPHA is not set"
}
