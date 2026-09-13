#!/usr/bin/env bats
# Covers the untraced helper: that the command still runs and still reports its
# own exit status, and that the DEBUG trap and functrace bats relies on for a
# stack trace are exactly as they were once it returns.

setup() {
  load helpers/json_setup.bash
}

@test "untraced: runs the command, with its arguments" {
  run untraced printf '%s-%s\n' api worker
  assert_success
  assert_output "api-worker"
}

@test "untraced: passes a failing command's exit status through" {
  run untraced sh -c 'exit 3'
  [ "$status" -eq 3 ]
}

@test "untraced: the command runs with no DEBUG trap set" {
  run untraced trap -p DEBUG
  assert_success
  assert_output ""
}

@test "untraced: the command runs with functrace off" {
  untraced eval 'flags="$-"'
  case "$flags" in
    *T*) fail "functrace was still on inside untraced" ;;
  esac
}

@test "untraced: puts the DEBUG trap back" {
  before="$(trap -p DEBUG)"
  untraced true
  [ "$(trap -p DEBUG)" = "$before" ]
}

@test "untraced: puts the DEBUG trap back after the command fails" {
  before="$(trap -p DEBUG)"
  untraced false || true
  [ "$(trap -p DEBUG)" = "$before" ]
}

@test "untraced: puts functrace back" {
  untraced true
  case "$-" in
    *T*) ;;
    *) fail "functrace was not restored" ;;
  esac
}

@test "untraced: leaves functrace off when it was off to begin with" {
  set +T
  untraced true
  flags="$-"
  set -T
  case "$flags" in
    *T*) fail "functrace was turned on by untraced" ;;
  esac
}
