#!/usr/bin/env bats
# Covers the stale-guard CLI's own decisions: when it watches at all, what it
# does with a verdict, and how long it keeps watching. The judgement itself is
# covered in test/forge.stale.bats.
#
# shellcheck disable=SC2030,SC2031
# SC2016: the single-quoted $-expressions are for the child shell.
# shellcheck disable=SC2016

setup() {
  load helpers/setup.bash

  LOG="$BATS_TEST_TMPDIR/log"
  : > "$LOG"
  export LOG
}

# Runs the CLI's main in a child shell with the judgement and the cancellation
# stubbed by $1, inside pipeline 4250 with a token unless PIPELINE or TOKEN says
# otherwise; the remaining arguments are the CLI's. The child's parent is the
# shell running this test, which lives for as long as the test does. The
# pipeline and the tokens are set here whatever the environment carries, so a
# run inside a real pipeline judges the same fixture as one outside.
guard() {
  local stubs="$1"
  shift
  # $0 is not the script's own name, so sourcing defines main without running
  # it, and the stubs are in place before main is called. PROJ is the repo
  # itself, whose manifest names the project forge__new_run_options asks about.
  env -u FORGE_PR_TOKEN SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" LOG="$LOG" \
    CI_PIPELINE_ID="${PIPELINE-4250}" FORGE_ADMIN_TOKEN="${TOKEN-x}" \
    SHELLOPS_STALE_GUARD_EVERY="${SHELLOPS_STALE_GUARD_EVERY-}" \
    bash -c '
source "$SHELLOPS_DIR/cli/stale-guard"
'"$stubs"'
main "$@"
' guard-under-test "$@"
}

# A judgement that never finds a reason.
fresh() {
  printf '%s\n' 'forge__stale__reason() { printf "\n"; }
forge__stale__cancel_current() { echo cancelled >> "$LOG"; }'
}

# A judgement that finds $1 every time.
stale() {
  printf '%s\n' "forge__stale__reason() { printf '%s\n' '$1'; }"'
forge__stale__cancel_current() { echo cancelled >> "$LOG"; }'
}

# A judgement that is fresh on its first call and finds $1 from the second.
stale_later() {
  printf '%s\n' "forge__stale__reason() { if [ -e \"\$LOG.asked\" ]; then printf '%s\n' '$1'; else : > \"\$LOG.asked\"; printf '\n'; fi; }"'
forge__stale__cancel_current() { echo cancelled >> "$LOG"; }'
}

# A judgement the forge could not make on its first call, and finds $1 from
# the second.
answered_later() {
  printf '%s\n' "forge__stale__reason() { if [ -e \"\$LOG.asked\" ]; then printf '%s\n' '$1'; else : > \"\$LOG.asked\"; return 1; fi; }"'
forge__stale__cancel_current() { echo cancelled >> "$LOG"; }'
}

# A judgement the forge could not make on its first two calls, and finds $1
# from the third.
answered_third() {
  printf '%s\n' "forge__stale__reason() { if [ -e \"\$LOG.asked.2\" ]; then printf '%s\n' '$1'; elif [ -e \"\$LOG.asked\" ]; then : > \"\$LOG.asked.2\"; return 1; else : > \"\$LOG.asked\"; return 1; fi; }"'
forge__stale__cancel_current() { echo cancelled >> "$LOG"; }'
}

# A judgement that finds $1 every time, whose first cancellation the forge
# refuses.
cancelled_later() {
  printf '%s\n' "forge__stale__reason() { printf '%s\n' '$1'; }"'
forge__stale__cancel_current() { if [ -e "$LOG.refused" ]; then echo cancelled >> "$LOG"; else : > "$LOG.refused"; return 1; fi; }'
}

# A judgement that finds $1 every time, and a forge that refuses every
# cancellation.
uncancellable() {
  printf '%s\n' "forge__stale__reason() { printf '%s\n' '$1'; }"'
forge__stale__cancel_current() { return 1; }'
}

@test "stale-guard --help: prints the usage" {
  run guard "$(fresh)" --help
  assert_success
  assert_output --partial "Usage: ops stale-guard"
}

@test "stale-guard: refuses an option it does not know" {
  run guard "$(fresh)" --watch
  assert_failure
  assert_output --partial "Unknown option: --watch"
}

@test "stale-guard: refuses a command to run" {
  run guard "$(fresh)" -- true
  assert_failure
  assert_output --partial "Unknown option: --"
}

@test "stale-guard: refuses an interval that is not a number of seconds" {
  run guard "$(fresh)" --every zero
  assert_failure
  assert_output --partial "not a number of seconds: 'zero'"
}

@test "stale-guard: refuses an interval from the environment that is not a number of seconds" {
  SHELLOPS_STALE_GUARD_EVERY=often run guard "$(fresh)"
  assert_failure
  assert_output --partial "not a number of seconds: 'often'"
}

@test "stale-guard: outside a pipeline there is nothing to watch" {
  PIPELINE="" run guard "$(stale closed)"
  assert_success
  assert_output --partial "not in a pipeline; nothing to watch"
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard: without a token there is nothing to watch" {
  TOKEN="" run guard "$(stale closed)"
  assert_success
  assert_output --partial "no forge token; nothing to watch"
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard --every 0: the guard is off, and nothing is watched" {
  run guard "$(stale closed)" --every 0
  assert_success
  assert_output --partial "turned off; nothing to watch"
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard: SHELLOPS_STALE_GUARD_EVERY=0 turns the guard off" {
  SHELLOPS_STALE_GUARD_EVERY=0 run guard "$(stale closed)"
  assert_success
  assert_output --partial "turned off; nothing to watch"
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard: SHELLOPS_STALE_GUARD_EVERY sets the interval, and --every overrides it" {
  SHELLOPS_STALE_GUARD_EVERY=30 run guard "$(stale closed)"
  assert_success
  assert_output --partial "watching pipeline 4250 every 30s."

  SHELLOPS_STALE_GUARD_EVERY=30 run guard "$(stale closed)" --every 45
  assert_success
  assert_output --partial "watching pipeline 4250 every 45s."
}

@test "stale-guard --once: a fresh run is worth finishing" {
  run guard "$(fresh)" --once
  assert_success
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard --once: a stale run is cancelled, with the reason" {
  run guard "$(stale superseded)" --once
  assert_failure 1
  assert_output --partial "pipeline 4250 is stale (the merge request's head moved); cancelling it."
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard -1: is --once" {
  run guard "$(stale superseded)" -1
  assert_failure 1
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard --once: a stale run the forge would not cancel still fails" {
  run guard "$(uncancellable closed)" --once
  assert_failure 1
  assert_output --partial "the cancellation failed"
  assert_equal "$(cat "$LOG")" ""
}

@test "stale-guard --once: a forge that cannot answer is no verdict" {
  run guard 'forge__stale__reason() { return 1; }' --once
  assert_success
  assert_output --partial "could not be asked; carrying on"
}

@test "stale-guard: says what it watches, and how often" {
  run guard "$(stale closed)" --every 30
  assert_success
  assert_output --partial "watching pipeline 4250 every 30s."
}

@test "stale-guard: a run stale at the first judgement is cancelled at once" {
  run guard "$(stale duplicate)"
  assert_success
  assert_output --partial "an older run of this commit is already going"
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard: a run that goes stale later is cancelled at the next judgement" {
  run guard "$(stale_later base-moved)" --every 1
  assert_success
  assert_output --partial "the target branch moved under the rebased tree"
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard: a forge that cannot answer is no verdict, and the watch goes on" {
  run guard "$(answered_later closed)" --every 1
  assert_success
  assert_output --partial "could not be asked; asking again in 2s."
  assert_output --partial "the merge request is closed"
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard: every unanswered ask doubles the wait until one is answered" {
  run guard "$(answered_third closed)" --every 1
  assert_success
  assert_output --partial "asking again in 2s."
  assert_output --partial "asking again in 4s."
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard: a cancellation the forge refuses is tried again at the next judgement" {
  run guard "$(cancelled_later closed)" --every 1
  assert_success
  assert_output --partial "the cancellation failed; the run carries on."
  assert_equal "$(cat "$LOG")" "cancelled"
}

@test "stale-guard: the watch ends once the process that started it is gone" {
  # The starter backgrounds the guard and stays up until the guard logs that
  # it is watching. That line is written after the guard has read the
  # starter's pid. A loaded runner spends the time sourcing the CLI, so the
  # starter waits up to start_wait seconds for the line. The guard then
  # checks its parent once a second, and the test waits up to end_wait
  # seconds for it to notice the starter has exited.
  fresh > "$LOG.stubs"
  local start_wait=180
  local end_wait=20
  START_WAIT="$start_wait" sh -c '
    env -u FORGE_PR_TOKEN SHELLOPS_DIR="$SHELLOPS_DIR" PROJ="$SHELLOPS_DIR" LOG="$LOG" \
      CI_PIPELINE_ID=4250 FORGE_ADMIN_TOKEN=x \
      bash -c "source \"\$SHELLOPS_DIR/cli/stale-guard\"; source \"\$LOG.stubs\"; main --every 1; echo ended >> \"\$LOG\"" \
      guard-under-test </dev/null >"$LOG.out" 2>&1 &
    waited=0
    until grep -q "watching pipeline" "$LOG.out" 2>/dev/null || [ "$waited" -ge "$START_WAIT" ]; do
      sleep 1
      waited=$((waited + 1))
    done
  '

  local waited=0
  until grep -q ended "$LOG" 2>/dev/null || [ "$waited" -ge "$end_wait" ]; do
    sleep 1
    waited=$((waited + 1))
  done
  run cat "$LOG.out"
  assert_output --partial "watching pipeline"
  assert_equal "$(cat "$LOG")" "ended"
}
