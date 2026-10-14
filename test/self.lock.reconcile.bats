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
stub_input() { printf "input %s %s\n" "$1" "$(@get "$2" '.name')" >> "$LOG"; @obj '.want' "$(@get "$2" '.name')"; }
stub_read() { printf "read %s %s\n" "$1" "$2" >> "$LOG"; @obj '.id' "$2" '.have' "x"; }
stub_drift() { if [ "${DRIFTED-0}" = 1 ]; then @true; else @false; fi; }
stub_create() { printf "create %s %s\n" "$1" "$(@get "$2" '.want')" >> "$LOG"; @obj '.id' "made-1" '.address' "gen@example"; }
stub_update() { printf "update %s %s\n" "$1" "$2" >> "$LOG"; @obj '.id' "$2" '.address' "gen@example"; }
stub_entry() { @obj '.id' "$(@get "$2" '.id')" '.address' "kept@example"; }

context() {
  @obj \
    '.section' things \
    '.key' name \
    '.declared' "$1" \
    '.recorded' "$2" \
    '.apply' "$3" \
    '.with' remote \
    '.with_field' system \
    '.callbacks' "$(@obj '.input' stub_input '.read' stub_read '.drift' stub_drift '.create' stub_create '.update' stub_update '.entry' stub_entry)"
}

# Settles the context and keeps the section in SETTLED and the announcements in SAID.
settle() {
  SETTLED="$(self__lock__reconcile__section "$1" 2> "$BATS_TEST_TMPDIR/said")"
  SAID="$(cat "$BATS_TEST_TMPDIR/said")"
}

@test "an item the section does not record is announced without apply, and created and recorded with it" {
  declared="$(@arr "$(@obj '.name' a)")"
  settle "$(context "$declared" "$(@obj)" false)"
  assert_equal "$SAID" 'things: a: would be created on remote.'
  assert_equal "$(@get "$SETTLED" '.a.id')" ""
  run cat "$LOG"
  refute_output --partial 'create'

  settle "$(context "$declared" "$(@obj)" true)"
  assert_equal "$SAID" 'things: a: created on remote.'
  assert_equal "$(@get "$SETTLED" '.a.id')" "made-1"
  assert_equal "$(@get "$SETTLED" '.a.address')" "gen@example"
  run cat "$LOG"
  assert_line --index 1 'input remote a'
  assert_line --index 2 'create remote a'
}

@test "an item the section records is read by that id and left as it is when nothing drifted" {
  declared="$(@arr "$(@obj '.name' a)")"
  recorded="$(@obj '.a' "$(@obj '.id' old-1 '.address' gen@example)")"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" 'things: a: unchanged on remote.'
  assert_equal "$(@get "$SETTLED" '.a.id')" "old-1"
  run cat "$LOG"
  assert_line --index 1 'read remote old-1'
  refute_output --partial 'update'
}

@test "an item that drifted is announced without apply and updated with it" {
  declared="$(@arr "$(@obj '.name' a)")"
  recorded="$(@obj '.a' "$(@obj '.id' old-1)")"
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
  declared="$(@arr "$(@obj '.name' a '.id' hand-made)")"
  recorded="$(@obj '.a' "$(@obj '.id' old-1)")"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$(@get "$SETTLED" '.a.id')" "hand-made"
  run cat "$LOG"
  assert_line --index 1 'read remote hand-made'
}

@test "an item moved to another system is created there and the old one is said to be left, and the entry records the system" {
  declared="$(@arr "$(@obj '.name' a '.system' other)")"
  recorded="$(@obj '.a' "$(@obj '.id' old-1 '.system' remote)")"
  settle "$(context "$declared" "$recorded" true)"
  assert_equal "$SAID" "$(printf 'things: a: left on remote on other.\nthings: a: created on other.')"
  assert_equal "$(@get "$SETTLED" '.a.id')" "made-1"
  assert_equal "$(@get "$SETTLED" '.a.system')" "other"
  run cat "$LOG"
  assert_line --index 1 'create other a'
  refute_output --partial 'read'
}

@test "a function that fails stops the walk, and the walk fails" {
  stub_input() { if [ "$(@get "$2" '.name')" = "b" ]; then echo "no b" >&2; return 1; fi; @obj '.want' "$(@get "$2" '.name')"; }
  declared="$(@arr "$(@obj '.name' a)" "$(@obj '.name' b)" "$(@obj '.name' c)")"
  run self__lock__reconcile__section "$(context "$declared" "$(@obj)" true)"
  assert_failure
  assert_output --partial 'no b'
  refute_output --partial 'things: c:'
}
