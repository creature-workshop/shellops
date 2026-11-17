#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "string tests: flags -z on a @get substitution written into the test" {
  __f="$(fixture inline.sh <<'FIX'
require_owner() {
  if [ -z "$(@get "$1" '.owner')" ]; then
    return 1
  fi
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "string tests: flags -n on a variable the function assigned from a structs call" {
  __f="$(fixture tracked.sh <<'FIX'
has_name() {
  __has_name__name="$(@get "$1" '.name')"
  [ -n "$__has_name__name" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
}

@test "string tests: tracks every structs verb, local, and the braced spelling" {
  __f="$(fixture verbs.sh <<'FIX'
first_and_rest() {
  local head=$(@first "$1")
  export tail="$(@rest "$1")"
  joined='$(@join "$1" ,)'
  if [ -z "${head}" ] || [ -n "$tail" ]; then
    return 1
  fi
  [ -z "$joined" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:5:"
  assert_output --partial "$__f:8:"
}

@test "string tests: flags the hand-rolled @defined, -z paired with = null" {
  __f="$(fixture hand_rolled.sh <<'FIX'
release_id() {
  __release_id__id="$(@get "$1" '.id')"
  if [ -z "$__release_id__id" ] || [ "$__release_id__id" = "null" ]; then
    return 1
  fi
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
}

@test "string tests: a later assignment from anything else releases the variable" {
  __f="$(fixture released.sh <<'FIX'
name_or_default() {
  __name="$(@get "$1" '.name')"
  __name="${2:-fallback}"
  [ -z "$__name" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: tracking is per function" {
  __f="$(fixture scoped.sh <<'FIX'
reader() {
  __value="$(@get "$1" '.value')"
  @defined "$__value"
}
other() {
  [ -z "$__value" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: accepts -z and -n on plain shell strings" {
  __f="$(fixture plain.sh <<'FIX'
configured() {
  __token="${TOKEN:-}"
  [ -n "$__token" ] && [ -z "$1" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: flags -n on a variable assigned from a command substitution" {
  __f="$(fixture listed.sh <<'FIX'
listed() {
  __listed__names="$(find "$1" -name '*.xml')"
  [ -n "$__listed__names" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
}

@test "string tests: accepts @defined on a structs value" {
  __f="$(fixture defined.sh <<'FIX'
has_owner() {
  __owner="$(@get "$1" '.owner')"
  @defined "$__owner" && @defined "$(@get "$1" '.repo')"
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: skips heredoc bodies" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
Never write [ -z "$(@get "$1" .x)" ]: @get answers null.
DOC
has_x() {
  @defined "$(@get "$1" .x)"
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: an allow marker exempts its line" {
  __f="$(fixture marked.sh <<'FIX'
has_suffix() {
  __suffix="$(@get "$1" '.suffix' '')"
  [ -n "$__suffix" ]  # structs-lint: allow -- a default is given, so empty is the only absence
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "string tests: skips the structs module and the pre-API layer" {
  __surface="$(fixture lib/structs/api.sh <<'FIX'
@defined() {
  [ "$1" != "null" ] && [ -n "$1" ]
}
FIX
)"
  __interp="$(fixture interpreter/dispatch.sh <<'FIX'
has_result() {
  __r="$(@get "$1" .r)"
  [ -n "$__r" ]
}
FIX
)"

  @obj empty
  run __structs__lint__no_string_tests "$empty" "$__surface" "$__interp"
  assert_success
  assert_output ""
}

@test "staged: flags a test introduced on an added line" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh "$(cat <<'FIX'
has_owner() {
  __owner=$(@get "$1" .owner)
  @defined "$__owner"
}
FIX
)" "$(cat <<'FIX'
has_owner() {
  __owner=$(@get "$1" .owner)
  [ -n "$__owner" ]
}
FIX
)"

  @obj added_only '.added_only' true
  run __structs__lint__no_string_tests "$added_only" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:3:'
}

@test "staged: ignores a pre-existing test on an untouched line" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh "$(cat <<'FIX'
has_owner() {
  __owner=$(@get "$1" .owner)
  [ -n "$__owner" ]
}
FIX
)" "$(cat <<'FIX'
has_owner() {
  __owner=$(@get "$1" .owner)
  [ -n "$__owner" ]
}
build() {
  printf x
}
FIX
)"

  @obj added_only '.added_only' true
  run __structs__lint__no_string_tests "$added_only" "$STAGED_FILE"
  assert_success
  assert_output ""
}

@test "cli: --check string-tests reports the check's own headline" {
  __f="$(cli_fixture inline.sh <<'FIX'
require_owner() {
  [ -z "$(@get "$1" '.owner')" ]
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check string-tests "$__f"
  assert_failure
  assert_output --partial "A printed answer is asked with @defined"
}

@test "string tests: every first-party shell source is clean" {
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/lint" --check string-tests
  assert_success
  assert_output ""
}
