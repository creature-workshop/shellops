#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# Covers the mutex lock (lib/lock/_mutex.sh, reached through lib/lock/api.sh):
# a queue's lease taken on a forge that holds none, refused while another tick
# holds it fresh, taken over once stale with the stale lease kept as history,
# the fence that lands a tick's writes only while it still holds the lease,
# the time limit held shorter than the staleness, and a tick told its limit
# has passed. Each case runs two clones of one bare repository standing in for
# the forge, on a clock the test advances.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/lock/api.sh"
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"

  FORGE="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/forge.git")"
  TICK_A="$(git__fixture_clone "$FORGE" "$BATS_TEST_TMPDIR/tick-a")"
  TICK_B="$(git__fixture_clone "$FORGE" "$BATS_TEST_TMPDIR/tick-b")"
  export PROJ="$TICK_A"

  # The clock the lease reads and the one its commits are dated by, held
  # still so an age is exact, and advanced by the case that needs time to
  # pass.
  NOW=1790000000
  time__epoch_seconds() { printf '%s\n' "$NOW"; }
  export GIT_COMMITTER_DATE="@$NOW +0000"
}

advance() {
  NOW=$((NOW + $1))
  export GIT_COMMITTER_DATE="@$NOW +0000"
}

# The options one dispatcher's tick takes the landing queue with: a minute
# of staleness and half of it as the limit.
options_for() {
  @set __options_for__out "$(lock__mutex__options landing "$1" "$2")" '.stale_after' 60 '.time_limit' 30
  println "$__options_for__out"
}

in_tick_b() {
  PROJ="$TICK_B" "$@"
}

git_a() {
  git -C "$TICK_A" "$@"
}

forge_ref() {
  git -C "$FORGE" rev-parse --verify --quiet "$1"
}

@test "lock__acquire mutex: takes a queue the forge holds no lease on, naming the dispatcher, the tick and the time" {
  run lock__acquire mutex "$(options_for dispatcher-1 tick-1)"
  assert_success
  @get held "$output" '.held'
  assert_equal "$held" true
  @get queue "$output" '.queue'
  assert_equal "$queue" landing
  @get ref "$output" '.ref'
  assert_equal "$ref" refs/scheduler/lease/landing
  @get dispatcher "$output" '.dispatcher'
  assert_equal "$dispatcher" dispatcher-1
  @get tick "$output" '.tick'
  assert_equal "$tick" tick-1
  @get taken_at "$output" '.taken_at'
  assert_equal "$taken_at" "$NOW"
  @get age "$output" '.age'
  assert_equal "$age" 0
  @get sha "$output" '.sha'
  assert_equal "$(forge_ref refs/scheduler/lease/landing)" "$sha"
  assert_equal "$(git -C "$FORGE" log -1 --format=%s refs/scheduler/lease/landing)" "lease landing: dispatcher-1 tick tick-1"
  assert_equal "$(git -C "$FORGE" log -1 --format='%(trailers:key=Dispatcher,valueonly)' refs/scheduler/lease/landing)" dispatcher-1
}

@test "lock__acquire mutex: refuses a second tick while the first holds the lease fresh, naming the holder" {
  first="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"
  advance 60

  run in_tick_b lock__acquire mutex "$(options_for dispatcher-2 tick-2)"
  assert_success
  @get held "$output" '.held'
  assert_equal "$held" false
  @get dispatcher "$output" '.dispatcher'
  assert_equal "$dispatcher" dispatcher-1
  @get tick "$output" '.tick'
  assert_equal "$tick" tick-1
  @get age "$output" '.age'
  assert_equal "$age" 60
  @get sha "$output" '.sha'
  @get first_sha "$first" '.sha'
  assert_equal "$sha" "$first_sha"
  @get second "$first" '.sha'
  assert_equal "$(forge_ref refs/scheduler/lease/landing)" "$second"
}

@test "lock__acquire mutex: takes over a lease older than the staleness, with the stale lease as its parent" {
  first="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"
  advance 61

  run in_tick_b lock__acquire mutex "$(options_for dispatcher-2 tick-2)"
  assert_success
  @get held "$output" '.held'
  assert_equal "$held" true
  @get dispatcher "$output" '.dispatcher'
  assert_equal "$dispatcher" dispatcher-2
  @get tick "$output" '.tick'
  assert_equal "$tick" tick-2
  @get age "$output" '.age'
  assert_equal "$age" 0
  @get sha "$output" '.sha'
  assert_equal "$(forge_ref refs/scheduler/lease/landing)" "$sha"
  @get first_sha "$first" '.sha'
  assert_equal "$(git -C "$FORGE" rev-parse 'refs/scheduler/lease/landing^')" "$first_sha"
}

@test "lock__acquire mutex: of two ticks racing for one free lease, the second is refused and names the first" {
  first="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"

  run in_tick_b lock__acquire mutex "$(options_for dispatcher-2 tick-2)"
  assert_success
  @get held "$output" '.held'
  assert_equal "$held" false
  @get sha "$output" '.sha'
  @get first_sha "$first" '.sha'
  assert_equal "$sha" "$first_sha"
}

@test "lock__acquire mutex: refuses options whose time limit is not shorter than the staleness, and takes nothing" {
  @set options "$(options_for dispatcher-1 tick-1)" '.time_limit' 60
  run lock__acquire mutex "$options"
  assert_failure
  assert_output --partial "shorter than the staleness"
  run forge_ref refs/scheduler/lease/landing
  assert_failure
}

@test "lock__fence mutex: lands the tick's writes in one push with its lease" {
  lease="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"
  git_a commit -q --allow-empty -m work

  run lock__fence mutex "$lease" HEAD:refs/heads/main
  assert_success
  assert_output true
  assert_equal "$(forge_ref refs/heads/main)" "$(git_a rev-parse HEAD)"
}

@test "lock__fence mutex: refuses every write of a tick whose lease was taken over, and the forge keeps none" {
  lease="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"
  advance 61
  taken_over="$(in_tick_b lock__acquire mutex "$(options_for dispatcher-2 tick-2)")"
  before="$(forge_ref refs/heads/main)"
  git_a commit -q --allow-empty -m work
  git_a notes add -m fact HEAD

  run lock__fence mutex "$lease" HEAD:refs/heads/main refs/notes/commits:refs/notes/commits
  assert_success
  assert_output false
  assert_equal "$(forge_ref refs/heads/main)" "$before"
  run forge_ref refs/notes/commits
  assert_failure
  @get sha "$taken_over" '.sha'
  assert_equal "$(forge_ref refs/scheduler/lease/landing)" "$sha"
}

@test "lock__fence mutex: with nothing to write, says whether the lease is still held" {
  lease="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"

  run lock__fence mutex "$lease"
  assert_success
  assert_output true

  advance 61
  in_tick_b lock__acquire mutex "$(options_for dispatcher-2 tick-2)" >/dev/null

  run lock__fence mutex "$lease"
  assert_success
  assert_output false
}

@test "lock__mutex__stale: false within the staleness, true past it" {
  lease="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"

  advance 60
  run lock__mutex__stale "$lease" 60
  assert_output false

  advance 1
  run lock__mutex__stale "$lease" 60
  assert_output true
}

@test "lock__mutex__expired: false within the time limit, true past it" {
  lease="$(lock__acquire mutex "$(options_for dispatcher-1 tick-1)")"

  advance 30
  run lock__mutex__expired "$lease"
  assert_output false

  advance 1
  run lock__mutex__expired "$lease"
  assert_output true
}

@test "lock__mutex__options / lock__mutex__ref: the defaults a lease is taken with, and where it lives" {
  run lock__mutex__options landing dispatcher-1 tick-1
  assert_success
  @get remote "$output" '.remote'
  assert_equal "$remote" origin
  @get stale_after "$output" '.stale_after'
  assert_equal "$stale_after" 1800
  @get time_limit "$output" '.time_limit'
  assert_equal "$time_limit" 1500

  run lock__mutex__ref landing
  assert_output refs/scheduler/lease/landing
}

@test "lock__names / lock__summary: the mutex is a lock the module loads, and says what it admits" {
  run lock__names
  assert_success
  @get first "$output" '.[0]'
  assert_equal "$first" mutex

  run lock__summary mutex
  assert_success
  assert_output --partial "One holder at a time"
}
