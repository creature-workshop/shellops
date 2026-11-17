#!/usr/bin/env bats
# The struct enum family: @enum declares a closed set of words once, binding a
# constant per member, so the function that answers one and the case that
# dispatches on the answer read the same name; @enum_values reads the set back
# and @enum_check holds a word from outside to it. A declaration runs at
# import, so it starts no subprocess. A misspelt reference is an unbound
# variable, a misspelt declaration fails naming the member.

setup() {
  load helpers/json_setup.bash
}

@test "@enum: binds PREFIX_MEMBER to each member's lower case, and keeps the values in order" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED
  assert_equal "$__t__TIP_TAGGED" 'tagged'
  assert_equal "$__t__TIP_RECORDED" 'recorded'
  assert_equal "$__t__TIP_UNRELEASED" 'unreleased'
  @enum_values values __t__TIP
  assert_equal "$(json_of "$values")" '["tagged","recorded","unreleased"]'
}

@test "@enum: MEMBER=value spells a value of its own beside the lower-cased ones" {
  @enum __t__TAG FUZZ=fuzz-runner LANDING
  assert_equal "$__t__TAG_FUZZ" 'fuzz-runner'
  assert_equal "$__t__TAG_LANDING" 'landing'
  @enum_values values __t__TAG
  assert_equal "$(json_of "$values")" '["fuzz-runner","landing"]'
}

@test "@enum: MEMBER=value may hold spaces, so a set of names from outside is an enum" {
  @enum __t__STATE IN_PROGRESS="In Progress" IN_REVIEW="In Review" LANDING="Landing"
  assert_equal "$__t__STATE_IN_PROGRESS" 'In Progress'
  assert_equal "$__t__STATE_IN_REVIEW" 'In Review'
  assert_equal "$__t__STATE_LANDING" 'Landing'
  @enum_values values __t__STATE
  assert_equal "$(json_of "$values")" '["In Progress","In Review","Landing"]'
  @enum_check checked __t__STATE "In Review"
  assert_equal "$checked" 'In Review'
  @enum_rank rank __t__STATE Landing
  assert_equal "$rank" 2

  run printing @enum_check __t__STATE Progress
  assert_failure
  assert_output --partial "not a value of __t__STATE: Progress (values: In Progress, In Review, Landing)"
  run printing @enum_check __t__STATE "In"
  assert_failure
}

@test "@enum: no members, a prefix that is not an identifier, a lower-case member, or a value with a character outside the shape is refused" {
  run @enum __t__TIP
  assert_failure
  assert_output --partial "at least one member"
  run @enum 1tip TAGGED
  assert_failure
  run @enum __t__TIP tagged
  assert_failure
  assert_output --partial "not a member name: tagged"
  run @enum __t__TIP "TAGGED=two*words"
  assert_failure
  assert_output --partial "not a member value for TAGGED"
  run @enum __t__TIP "TAGGED=two
words"
  assert_failure
  assert_output --partial "not a member value for TAGGED"
}

@test "@enum: declaring the same set again is harmless, a different set is refused naming the first" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED
  run @enum __t__TIP TAGGED RECORDED UNRELEASED
  assert_success
  run @enum __t__TIP TAGGED RECORDED
  assert_failure
  assert_output --partial "already declared with values: tagged, recorded, unreleased"
}

@test "@enum_values: an enum nobody declared fails by name" {
  run printing @enum_values __t__NOPE
  assert_failure
  assert_output --partial "no enum declared as: __t__NOPE"
}

@test "@enum_check: a value of the set prints as itself, a word outside it fails naming the values" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED
  @enum_check checked __t__TIP recorded
  assert_equal "$checked" 'recorded'
  run printing @enum_check __t__TIP taged
  assert_failure
  assert_output --partial "not a value of __t__TIP: taged (values: tagged, recorded, unreleased)"
}

@test "@enum_rank: a member's place in declaration order, and a word outside the set fails naming the values" {
  @enum __t__TIER DEV ALPHA BETA RC
  @enum_rank rank __t__TIER dev
  assert_equal "$rank" 0
  @enum_rank rank __t__TIER rc
  assert_equal "$rank" 3

  run printing @enum_rank __t__TIER stable
  assert_failure
  assert_output --partial "not a value of __t__TIER: stable (values: dev, alpha, beta, rc)"

  run printing @enum_rank __t__NOBODY dev
  assert_failure
  assert_output --partial "no enum declared as: __t__NOBODY"
}

@test "@enum_rank: a member's spelled word ranks by its place, digits, dashes and dots included" {
  @enum __t__RUNNER FUZZ=fuzz-runner TWO=v2 NIGHTLY=nightly.2026 PLUS=c++
  @enum_rank rank __t__RUNNER fuzz-runner
  assert_equal "$rank" 0
  @enum_rank rank __t__RUNNER v2
  assert_equal "$rank" 1
  @enum_rank rank __t__RUNNER nightly.2026
  assert_equal "$rank" 2
  @enum_rank rank __t__RUNNER c++
  assert_equal "$rank" 3

  run printing @enum_rank __t__RUNNER v
  assert_failure
  assert_output --partial "not a value of __t__RUNNER: v"
}

@test "a case over an enum reads its arms through the constants" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED
  arm_for() {
    case "$1" in
      "$__t__TIP_TAGGED") printf 'skip\n' ;;
      "$__t__TIP_RECORDED") printf 'tag\n' ;;
      "$__t__TIP_UNRELEASED") printf 'cut\n' ;;
    esac
  }
  assert_equal "$(arm_for tagged)" 'skip'
  assert_equal "$(arm_for recorded)" 'tag'
  assert_equal "$(arm_for unreleased)" 'cut'
}

@test "a case over an enum whose words hold spaces still reads its arms through the constants" {
  @enum __t__STATE IN_PROGRESS="In Progress" IN_REVIEW="In Review"
  arm_for() {
    case "$1" in
      "$__t__STATE_IN_PROGRESS") printf 'working\n' ;;
      "$__t__STATE_IN_REVIEW") printf 'reviewing\n' ;;
      *) printf 'other\n' ;;
    esac
  }
  assert_equal "$(arm_for "In Progress")" 'working'
  assert_equal "$(arm_for "In Review")" 'reviewing'
  assert_equal "$(arm_for "In")" 'other'
}

@test "two enums keep their own values" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED
  @enum __t__DIRECTION UP DOWN
  @enum_values values __t__DIRECTION
  assert_equal "$(json_of "$values")" '["up","down"]'
  run printing @enum_check __t__TIP up
  assert_failure
}

@test "@enum and @enum_check: a declaration and a check start no subprocess" {
  command -v strace >/dev/null 2>&1 || skip "strace is not installed"
  import "$SHELLOPS_DIR/lib/forks/api.sh"
  api="$SHELLOPS_DIR/lib/structs/api.sh"
  forks__trace "$BATS_TEST_TMPDIR/import.txt" bash -c ". '$api'"
  forks__trace "$BATS_TEST_TMPDIR/enum.txt" bash -c ". '$api'; @enum __t__TIP TAGGED RECORDED UNRELEASED; @enum_check ok __t__TIP recorded"
  assert_equal "$(forks__totals "$BATS_TEST_TMPDIR/enum.txt")" "$(forks__totals "$BATS_TEST_TMPDIR/import.txt")"
}

@test "@enum: declares the prefix as a type, whose is holds a word to the set, from checks it and values lists it" {
  @enum __t__TIP TAGGED RECORDED UNRELEASED

  run kinds__registered type __t__TIP
  assert_output true
  run kinds__call type __t__TIP is recorded
  assert_success
  run kinds__call type __t__TIP is shipped
  assert_failure
  assert_equal "$(kinds__call type __t__TIP from recorded)" 'recorded'
  assert_equal "$(json_of "$(kinds__call type __t__TIP values)")" '["tagged","recorded","unreleased"]'
}
