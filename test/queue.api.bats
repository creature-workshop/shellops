#!/usr/bin/env bats
# Covers the queue kind (lib/queue/api.sh) and its two disciplines: priority
# (lib/queue/_priority.sh), a person's priority first, then readiness, then
# the iid; and fifo (lib/queue/_fifo.sh), readiness alone.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/queue/api.sh"
}

entry() {
  @obj __entry__out '.iid' "$1" '.priority' "$2" '.ready_at' "$3"
  println "$__entry__out"
}

iids() {
  @pluck __iids__iid "$1" '.iid'
  json_of "$__iids__iid"
}

@test "queue__order priority: the highest priority first, then the earliest readiness, then the lowest iid" {
  @arr entries "$(entry 1 0 5)" "$(entry 2 2 9)" "$(entry 3 2 7)" "$(entry 4 2 7)"

  run queue__order priority "$entries"
  assert_success
  assert_equal "$(json_of "$(iids "$output")")" '[3,4,2,1]'
}

@test "queue__order priority: a missing priority counts as 0, so an old entry rises past it" {
  @obj iid '.iid' 1 '.ready_at' 5
  @arr entries "$iid" "$(entry 2 0 9)"

  run queue__order priority "$entries"
  assert_success
  assert_equal "$(json_of "$(iids "$output")")" '[1,2]'
}

@test "queue__order fifo: readiness alone, then the iid, whatever the priority" {
  @arr entries "$(entry 1 5 9)" "$(entry 2 0 5)" "$(entry 3 0 5)"

  run queue__order fifo "$entries"
  assert_success
  assert_equal "$(json_of "$(iids "$output")")" '[2,3,1]'
}

@test "queue__order: an empty queue orders to an empty queue" {
  @arr empty
  run queue__order priority "$empty"
  assert_success
  @len count "$output"
  assert_equal "$count" 0
}

@test "queue__names / queue__summary: both disciplines load, each saying how it orders" {
  run queue__names
  assert_success
  @pluck value "$output" '.'
  assert_equal "$(json_of "$value")" '["fifo","priority"]'

  run queue__summary priority
  assert_output --partial "priority first"

  run queue__summary fifo
  assert_output --partial "Readiness alone"
}
