#!/usr/bin/env bats
# The enum-arms check: a case arm made of one word that a printf or echo in
# the same file prints, a bare literal or a constant the file assigns by
# hand, is an enum written by hand. A constant @enum bound is assigned
# nowhere, so a declared enum's arms pass; the words the boolean check owns
# are left to it; heredoc bodies never count; the allow marker exempts an
# arm; and the staged mode reports only arms the diff added.
# shellcheck disable=SC2016  # the staged fixtures are source text, expanded nowhere

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "flags each arm whose bare word a function in the file prints, quoted or not, wherever the function sits" {
  __f="$(fixture arms.sh <<'FIX'
land() {
  case "$(releases__tip_state "$1")" in
    tagged) skip ;;
    "recorded") tag ;;
    'unreleased') cut ;;
    other) nothing ;;
  esac
}
releases__tip_state() {
  if tagged_p; then
    printf '%s\n' "tagged"
  elif recorded_p; then
    printf 'recorded\n'
  else
    echo unreleased
  fi
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  assert_output --partial "$__f:4:"
  assert_output --partial "$__f:5:"
  refute_output --partial "$__f:6:"
}

@test "flags an arm quoting a constant that a function prints, the module-constant form, in either brace spelling" {
  __f="$(fixture constants.sh <<'FIX'
__mod__TAGGED="tagged"
__mod__RECORDED="recorded"
state() {
  if tagged_p; then
    printf '%s\n' "$__mod__TAGGED"
  else
    echo "${__mod__RECORDED}"
  fi
}
land() {
  case "$(state)" in
    "$__mod__TAGGED") skip ;;
    "${__mod__RECORDED}") tag ;;
    "$__mod__OTHER") other ;;
  esac
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:12:"
  assert_output --partial "$__f:13:"
  refute_output --partial "$__f:14:"
}

@test "ignores arms nothing prints, boolean arms, globs, alternatives, and the constants of a declared enum" {
  __f="$(fixture clean.sh <<'FIX'
@enum __mod__TIP TAGGED RECORDED
answer() {
  printf 'true\n'
  printf 'yes\n'
  printf '%s\n' "$__mod__TIP_TAGGED"
}
dispatch() {
  case "$1" in
    true) one ;;
    ""|auto) two ;;
    --*) three ;;
    "$__mod__TIP_TAGGED") four ;;
    "${__mod__TIP_RECORDED}") five ;;
    other) six ;;
    *) seven ;;
  esac
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "a word printed or matched inside a heredoc never counts" {
  __f="$(fixture heredoc.sh <<'FIX'
: <<'DOC'
Prints tagged when the tip is tagged:
  tagged) skip ;;
DOC
state() {
  printf 'tagged\n'
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__f"
  assert_success
}

@test "an allow marker on or within three lines above the arm exempts it" {
  __f="$(fixture allowed.sh <<'FIX'
state() {
  printf 'tagged\n'
}
land() {
  case "$1" in
    # structs-lint: allow -- the word is a git ref state, not a member of a set
    tagged) skip ;;
    ""|auto) other ;;
    --*) flag ;;
    recorded) tag ;;
  esac
}
recorded() {
  echo recorded
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__f"
  assert_failure
  refute_output --partial "$__f:7:"
  assert_output --partial "$__f:10:"
}

@test "two files in one scan keep their words apart" {
  __a="$(fixture a.sh <<'FIX'
state() {
  printf 'tagged\n'
}
FIX
)"
  __b="$(fixture b.sh <<'FIX'
land() {
  case "$1" in
    tagged) skip ;;
  esac
}
FIX
)"

  @obj empty
  run __structs__lint__no_enum_arms "$empty" "$__a" "$__b"
  assert_success
}

@test "staged: flags an arm the diff added and ignores a pre-existing one" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'state() {
  printf "tagged\n"
  printf "recorded\n"
}
land() {
  case "$1" in
    tagged) skip ;;
  esac
}' 'state() {
  printf "tagged\n"
  printf "recorded\n"
}
land() {
  case "$1" in
    tagged) skip ;;
    recorded) tag ;;
  esac
}'

  @obj added_only '.added_only' true
  run __structs__lint__no_enum_arms "$added_only" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:8:    recorded) tag ;;'
  refute_output --partial 'mod.sh:7:'
}

@test "cli: the check is registered, listed with its rule, and runs by name" {
  __f="$(cli_fixture arms.sh <<'FIX'
state() {
  printf 'tagged\n'
}
land() {
  case "$1" in
    tagged) skip ;;
  esac
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --list
  assert_output --partial "enum-arms"
  run "$SHELLOPS_DIR/cli/lint" --check enum-arms "$__f"
  assert_failure
  assert_output --partial "$__f:6:"
  assert_output --partial "enum written by hand"
}
