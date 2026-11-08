#!/usr/bin/env bats
# lib/self/lock/reconcile: a declared list settled against a remote through the
# functions a context names. The functions are stubs that record what they
# were asked and answer canned items, so what is under test is the walk:
# the id an item is found by, the create, the update on drift, the announce
# without apply, and the stop on a failing function.
#
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/self/lock/reconcile.sh"
  LOG="$BATS_TEST_TMPDIR/log"
  : > "$LOG"
  export LOG
}

# The remote answers one item that matches its input unless DRIFTED says otherwise.
stub_input() { @get at1 "$2" '.name'; @get at2 "$2" '.name'; printf "input %s %s\n" "$1" "$at1" >> "$LOG"; @obj __stub_input__out '.want' "$at2"; println "$__stub_input__out"; }
stub_read() { printf "read %s %s\n" "$1" "$2" >> "$LOG"; @obj __stub_read__out '.id' "$2" '.have' "x"; println "$__stub_read__out"; }
stub_drift() { if [ "${DRIFTED-0}" = 1 ]; then @true __stub_drift__out; println "$__stub_drift__out"; else @false __stub_drift__out; println "$__stub_drift__out"; fi; }
stub_create() { @get __stub_drift__get_3 "$2" '.want'; printf "create %s %s\n" "$1" "$__stub_drift__get_3" >> "$LOG"; @obj __stub_create__out '.id' "made-1" '.address' "gen@example"; println "$__stub_create__out"; }
stub_update() { printf "update %s %s\n" "$1" "$2" >> "$LOG"; @obj __stub_update__out '.id' "$2" '.address' "gen@example"; println "$__stub_update__out"; }
stub_entry() { @get __stub_update__get_4 "$2" '.id'; @obj __stub_entry__out '.id' "$__stub_update__get_4" '.address' "kept@example"; println "$__stub_entry__out"; }

context() {
  @obj __context__obj_5 '.input' stub_input '.read' stub_read '.drift' stub_drift '.create' stub_create '.update' stub_update '.entry' stub_entry
  @obj __context__out \
    '.section' things \
    '.key' name \
    '.declared' "$1" \
    '.recorded' "$2" \
    '.apply' "$3" \
    '.with' remote \
    '.with_field' system \
    '.callbacks' "$__context__obj_5"
  println "$__context__out"
}

# Settles the context and keeps the section in SETTLED and the announcements in SAID.
settle() {
  SETTLED="$(self__lock__reconcile__section "$1" 2> "$BATS_TEST_TMPDIR/said")"
  SAID="$(cat "$BATS_TEST_TMPDIR/said")"
}

@test "an item the section does not record is announced without apply, and created and recorded with it" {
  @obj at6 '.name' a
  @arr declared "$at6"
  @obj at7
  settle "$(context "$declared" "$at7" false)"
  assert_equal "$SAID" 'things: a: would be created on remote.'
  @get at8 "$SETTLED" '.a.id'
  assert_equal "$at8" ""
  run cat "$LOG"
  refute_output --partial 'create'

  @obj at9
  settle "$(context "$declared" "$at9" true)"
  assert_equal "$SAID" 'things: a: created on remote.'
  @get at10 "$SETTLED" '.a.id'
  assert_equal "$at10" "made-1"
  @get at11 "$SETTLED" '.a.address'
  assert_equal "$at11" "gen@example"
  run cat "$LOG"
  assert_line --index 1 'input remote a'
  assert_line --index 2 'create remote a'
}

@test "an item the section records is read by that id and left as it is when nothing drifted" {
  @obj at12 '.name' a
  @arr declared "$at12"
  @obj at13 '.id' old-1 '.address' gen@example
  @obj recorded '.a' "$at13"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" 'things: a: unchanged on remote.'
  @get at14 "$SETTLED" '.a.id'
  assert_equal "$at14" "old-1"
  run cat "$LOG"
  assert_line --index 1 'read remote old-1'
  refute_output --partial 'update'
}

@test "an item that drifted is announced without apply and updated with it" {
  @obj at15 '.name' a
  @arr declared "$at15"
  @obj at16 '.id' old-1
  @obj recorded '.a' "$at16"
  DRIFTED=1 run self__lock__reconcile__section "$(context "$declared" "$recorded" false)"
  assert_success
  assert_output --partial 'things: a: would be updated on remote.'
  run cat "$LOG"
  refute_output --partial 'update'

  DRIFTED=1 run self__lock__reconcile__section "$(context "$declared" "$recorded" true)"
  assert_success
  assert_output --partial 'things: a: updated on remote.'
  run cat "$LOG"
  assert_output --partial 'update remote old-1'
}

@test "a declaration that names an id is found by it, ahead of what the section records" {
  @obj at17 '.name' a '.id' hand-made
  @arr declared "$at17"
  @obj at18 '.id' old-1
  @obj recorded '.a' "$at18"
  settle "$(context "$declared" "$recorded" true)"
  @get at19 "$SETTLED" '.a.id'
  assert_equal "$at19" "hand-made"
  run cat "$LOG"
  assert_line --index 1 'read remote hand-made'
}

@test "an item moved to another system is created there and the old one is said to be left, and the entry records the system" {
  @obj at20 '.name' a '.system' other
  @arr declared "$at20"
  @obj at21 '.id' old-1 '.system' remote
  @obj recorded '.a' "$at21"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" "$(printf 'things: a: left on remote on other.\nthings: a: created on other.')"
  @get at22 "$SETTLED" '.a.id'
  assert_equal "$at22" "made-1"
  @get at23 "$SETTLED" '.a.system'
  assert_equal "$at23" "other"
  run cat "$LOG"
  assert_line --index 1 'create other a'
  refute_output --partial 'read'
}

@test "a function that fails stops the walk, and the walk fails" {
  stub_input() { @get at24 "$2" '.name'; @get at25 "$2" '.name'; if [ "$at24" = "b" ]; then echo "no b" >&2; return 1; fi; @obj __stub_input__out '.want' "$at25"; println "$__stub_input__out"; }
  @obj at26 '.name' a
  @obj at27 '.name' b
  @obj at28 '.name' c
  @arr declared "$at26" "$at27" "$at28"
  @obj at29
  run self__lock__reconcile__section "$(context "$declared" "$at29" true)"
  assert_failure
  assert_output --partial 'no b'
  refute_output --partial 'things: c:'
}
