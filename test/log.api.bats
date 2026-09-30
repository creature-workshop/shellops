#!/usr/bin/env bats
# Covers lib/log: every level writes one line to stderr with its prefix and
# leaves stdout alone, since stdout is the return channel; println writes each
# argument as its own line on stdout; banner boxes a message in a rule at
# least forty columns wide.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/log/api.sh"
}

# Runs a logger and captures its stderr alone, so a test can show stdout stayed
# empty.
stderr_of() {
  { "$@" >/dev/null; } 2>&1
}

@test "log: writes the message to stderr and nothing to stdout" {
  run stderr_of log "hello"
  assert_success
  assert_output "hello"

  stdout="$(log "hello" 2>/dev/null)"
  assert_equal "$stdout" ""
}

@test "info, warn, error, fatal, hint: prefix the message with their level" {
  run stderr_of info "one"
  assert_output "INFO: one"
  run stderr_of warn "two"
  assert_output "WARN: two"
  run stderr_of error "three"
  assert_output "ERROR: three"
  run stderr_of fatal "four"
  assert_output "FATAL: four"
  run stderr_of hint "five"
  assert_output "HINT: five"
}

@test "log: an absent message logs an empty line" {
  run stderr_of log
  assert_success
  assert_output ""
}

@test "println: prints each argument as its own line on stdout" {
  run println ready
  assert_success
  assert_output "ready"

  run println one two
  assert_success
  assert_line --index 0 "one"
  assert_line --index 1 "two"

  err="$({ println ready >/dev/null; } 2>&1)"
  assert_equal "$err" ""
}

@test "println: an absent argument prints an empty line" {
  run println
  assert_success
  assert_output ""
}

@test "prompt: writes the message to stderr without a newline" {
  result="$({ prompt "answer? " >/dev/null; } 2>&1; printf '|')"
  assert_equal "$result" "answer? |"
}

@test "banner: boxes a short message in a forty-column rule, centered" {
  run stderr_of banner "hi"
  assert_success
  assert_line --index 0 "$(printf '%40s' '' | tr ' ' '-')"
  assert_line --index 1 "$(printf '%19s%s%19s' '' 'hi' '')"
  assert_line --index 2 "$(printf '%40s' '' | tr ' ' '-')"
}

@test "banner: a long message widens the rule to the message plus four each side" {
  message="a message wider than the minimum banner width"
  run stderr_of banner "$message"
  assert_success
  width=$(( ${#message} + 8 ))
  assert_line --index 0 "$(printf "%${width}s" '' | tr ' ' '-')"
  assert_line --index 1 "    $message    "
}

@test "tab: prints one tab and nothing else" {
  assert_equal "$(tab | od -An -c | tr -d ' ')" '\t'
}
