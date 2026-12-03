#!/usr/bin/env bats
# Covers the command kind (lib/commands/api.sh) and its first plugin,
# traced: a command run under strace. The cases that trace need strace and
# skip where the host cannot trace.

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/commands/api.sh" \
    "$SHELLOPS_DIR/lib/process/api.sh"

  TRACE="$BATS_TEST_TMPDIR/trace.txt"
  mkdir -p "$BATS_TEST_TMPDIR/empty"
}

# Prints the options of a traced run that writes its trace to TRACE and
# records the calls <calls>.
options_recording() {
  @wrap __options_recording__record "$TRACE"
  @wrap __options_recording__calls "$1"
  @obj __options_recording__out \
    '.record' "$__options_recording__record" \
    '.calls' "$__options_recording__calls"
  println "$__options_recording__out"
}

skip_unless_traceable() {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  @is_true "$(commands__permitted traced)" || skip "ptrace is not permitted here"
}

@test "commands__names: lists the plugins in load order" {
  run commands__names
  assert_success
  assert_equal "$(json_of "$output")" '["traced"]'
}

@test "commands__summary traced: says how the plugin runs a command, in one line" {
  run commands__summary traced
  assert_success
  assert_output "Runs a command under strace and records the calls it makes."
}

@test "commands__permitted traced: false without strace on the PATH" {
  PATH="$BATS_TEST_TMPDIR/empty" run commands__permitted traced
  assert_output false
}

@test "commands__run traced: refuses when the host cannot trace, naming why" {
  options="$(options_recording execve)"

  PATH="$BATS_TEST_TMPDIR/empty" run commands__run traced "$options" true
  assert_failure
  assert_output --partial "cannot trace"
}

@test "commands__run traced: returns the command's status and records the calls the options name, and no others" {
  skip_unless_traceable
  options="$(options_recording execve)"

  run commands__run traced "$options" sh -c 'exit 3'
  assert_failure 3
  run grep -c 'execve(' "$TRACE"
  assert_success
  run grep -c 'openat(' "$TRACE"
  assert_output 0
}

@test "commands__run traced: returns when the command exits, and ends a process the command left running" {
  skip_unless_traceable
  options="$(options_recording execve)"

  SECONDS=0
  run commands__run traced "$options" \
    sh "$SHELLOPS_DIR/lib/commands/traced/leaves_process.fixture.sh" "$BATS_TEST_TMPDIR/left.pid"
  assert_failure 3
  [ "$SECONDS" -lt 60 ]

  run process__alive "$(cat "$BATS_TEST_TMPDIR/left.pid")"
  assert_output false
}

@test "commands__run traced: the first process in the trace is the command" {
  skip_unless_traceable
  options="$(options_recording execve)"

  run commands__run traced "$options" true
  assert_success
  run head -n 1 "$TRACE"
  assert_output --regexp '^[0-9]+ +execve\("[^"]*/true", \["true"\]'
}

@test "__commands__traced__watcher__followed: lists no process for a tracer that is not a pid" {
  __commands__traced__watcher__followed files 0
  assert_equal "$files" ""

  __commands__traced__watcher__followed files ""
  assert_equal "$files" ""
}
