#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "boolean tests: flags a value tested against true or false with = and !=" {
  __f="$(fixture literal.sh <<'FIX'
gate() {
  if [ "$(is_named "$1")" = true ]; then
    return 0
  fi
  [ "$__gate__table" != true ] || return 0
  test "$__gate__flag" = false
}
FIX
)"

  @obj empty
  run __structs__lint__no_boolean_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:5:"
  assert_output --partial "$__f:6:"
}

@test "boolean tests: flags the quoted literal and the double-bracket test" {
  __f="$(fixture quoted.sh <<'FIX'
gate() {
  [ "$1" = "true" ] && return 0
  [[ "$1" == 'false' ]]
}
FIX
)"

  @obj empty
  run __structs__lint__no_boolean_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:3:"
}

@test "boolean tests: passes @is_true, @is_false, and a test against any other word" {
  __f="$(fixture verbs.sh <<'FIX'
gate() {
  @is_true "$(is_named "$1")" || return 0
  if ! @is_false "$__gate__flag"; then
    return 1
  fi
  [ "$__gate__form" = one-page ] || return 0
  @succeeds test "$__gate__form" = one-page
}
FIX
)"

  @obj empty
  run __structs__lint__no_boolean_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "boolean tests: passes a line the allow marker covers, and a heredoc that shows the shape" {
  __f="$(fixture allowed.sh <<'FIX'
: <<'DOC'
Usage: if [ "$(f)" = true ]; then
DOC
gate() {
  # structs-lint: allow -- the word true here is a string the caller typed
  [ "$1" = true ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_boolean_tests "$empty" "$__f"
  assert_success
  assert_output ""
}
