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
stub_input() { @get name "$2" '.name'; printf "input %s %s\n" "$1" "$name" >> "$LOG"; @obj __stub_input__out '.want' "$name"; println "$__stub_input__out"; }
stub_read() { printf "read %s %s\n" "$1" "$2" >> "$LOG"; @obj __stub_read__out '.id' "$2" '.have' "x"; println "$__stub_read__out"; }
stub_drift() { if [ "${DRIFTED-0}" = 1 ]; then @true __stub_drift__out; println "$__stub_drift__out"; else @false __stub_drift__out; println "$__stub_drift__out"; fi; }
stub_create() { @get __stub_drift__want "$2" '.want'; printf "create %s %s\n" "$1" "$__stub_drift__want" >> "$LOG"; @obj __stub_create__out '.id' "made-1" '.address' "gen@example"; println "$__stub_create__out"; }
stub_update() { printf "update %s %s\n" "$1" "$2" >> "$LOG"; @obj __stub_update__out '.id' "$2" '.address' "gen@example"; println "$__stub_update__out"; }
stub_entry() { @get __stub_update__id "$2" '.id'; @obj __stub_entry__out '.id' "$__stub_update__id" '.address' "kept@example"; println "$__stub_entry__out"; }

context() {
  @obj __context__callbacks '.input' stub_input '.read' stub_read '.drift' stub_drift '.create' stub_create '.update' stub_update '.entry' stub_entry
  @obj __context__out \
    '.section' things \
    '.key' name \
    '.declared' "$1" \
    '.recorded' "$2" \
    '.apply' "$3" \
    '.with' remote \
    '.with_field' system \
    '.callbacks' "$__context__callbacks"
  println "$__context__out"
}

# Settles the context and keeps the section in SETTLED and the announcements in SAID.
settle() {
  SETTLED="$(self__lock__reconcile__section "$1" 2> "$BATS_TEST_TMPDIR/said")"
  SAID="$(cat "$BATS_TEST_TMPDIR/said")"
}

@test "an item the section does not record is announced without apply, and created and recorded with it" {
  @obj name '.name' a
  @arr declared "$name"
  @obj empty
  settle "$(context "$declared" "$empty" false)"
  assert_equal "$SAID" 'things: a: would be created on remote.'
  @get id "$SETTLED" '.a.id'
  assert_equal "$id" ""
  run cat "$LOG"
  refute_output --partial 'create'

  @obj empty
  settle "$(context "$declared" "$empty" true)"
  assert_equal "$SAID" 'things: a: created on remote.'
  @get a_id "$SETTLED" '.a.id'
  assert_equal "$a_id" "made-1"
  @get address "$SETTLED" '.a.address'
  assert_equal "$address" "gen@example"
  run cat "$LOG"
  assert_line --index 1 'input remote a'
  assert_line --index 2 'create remote a'
}

@test "an item the section records is read by that id and left as it is when nothing drifted" {
  @obj name '.name' a
  @arr declared "$name"
  @obj entry '.id' old-1 '.address' gen@example
  @obj recorded '.a' "$entry"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" 'things: a: unchanged on remote.'
  @get id "$SETTLED" '.a.id'
  assert_equal "$id" "old-1"
  run cat "$LOG"
  assert_line --index 1 'read remote old-1'
  refute_output --partial 'update'
}

@test "an item that drifted is announced without apply and updated with it" {
  @obj name '.name' a
  @arr declared "$name"
  @obj entry '.id' old-1
  @obj recorded '.a' "$entry"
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
  @obj name '.name' a '.id' hand-made
  @arr declared "$name"
  @obj entry '.id' old-1
  @obj recorded '.a' "$entry"
  settle "$(context "$declared" "$recorded" true)"
  @get id "$SETTLED" '.a.id'
  assert_equal "$id" "hand-made"
  run cat "$LOG"
  assert_line --index 1 'read remote hand-made'
}

@test "an item moved to another system is created there and the old one is said to be left, and the entry records the system" {
  @obj name '.name' a '.system' other
  @arr declared "$name"
  @obj entry '.id' old-1 '.system' remote
  @obj recorded '.a' "$entry"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" "$(printf 'things: a: left on remote on other.\nthings: a: created on other.')"
  @get id "$SETTLED" '.a.id'
  assert_equal "$id" "made-1"
  @get system "$SETTLED" '.a.system'
  assert_equal "$system" "other"
  run cat "$LOG"
  assert_line --index 1 'create other a'
  refute_output --partial 'read'
}

@test "a function that fails stops the walk, and the walk fails" {
  stub_input() { @get name "$2" '.name'; if [ "$name" = "b" ]; then echo "no b" >&2; return 1; fi; @obj __stub_input__out '.want' "$name"; println "$__stub_input__out"; }
  @obj first '.name' a
  @obj second '.name' b
  @obj third '.name' c
  @arr declared "$first" "$second" "$third"
  @obj empty
  run self__lock__reconcile__section "$(context "$declared" "$empty" true)"
  assert_failure
  assert_output --partial 'no b'
  refute_output --partial 'things: c:'
}
