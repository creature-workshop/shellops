#!/usr/bin/env bats
# Covers the version_format kind (lib/versions/_format.sh) and its two
# formats: increment (lib/versions/_increment.sh), the tier then a count of
# its own; and counter (lib/versions/_counter.sh), one counter per version
# then the tier, the tier alone on the trunk.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/versions/api.sh"

  TEST_REPO="$(mktemp -d)"
  export GIT_REPO="$TEST_REPO"
  cd "$TEST_REPO" || return
  git init -q
  git config user.email "test@test.com"
  git config user.name "Test"
  echo "init" > file.txt
  git add file.txt
  git commit -q -m "initial"
}

teardown() {
  rm -rf "$TEST_REPO"
}

make_tagged_commit() {
  echo "$1" >> file.txt
  git add file.txt
  git commit -q -m "commit for $1"
  git tag -a "$1" -m "$1"
}

# A manifest declaring the format $1, or none for an empty $1.
declare_format() {
  DECLARED="$1"
  manifest__present() { @true __manifest__present__out; println "$__manifest__present__out"; }
  manifest__get() {
    case "$1" in
      version_format) echo "${DECLARED:-increment}" ;;
      *) return 1 ;;
    esac
  }
}

@test "versions__format__names: both formats load, each saying how it spells a name" {
  run versions__format__names
  assert_success
  @join joined "$output" ' '
  assert_equal "$joined" "counter increment"

  run versions__format__call increment summary
  assert_output --partial "count of its own"
  run versions__format__call counter summary
  assert_output --partial "One counter per version"
}

@test "versions__format_of: the format whose @is reads the part, and a refusal for a part none reads" {
  assert_equal "$(versions__format_of dev.9)" increment
  assert_equal "$(versions__format_of 9.dev)" counter
  assert_equal "$(versions__format_of dev)" counter

  run versions__format_of 9
  assert_failure
  assert_output --partial "'9' is not a prerelease part any format reads"
  run versions__format_of 9.dev.1
  assert_failure
}

@test "versions__format: increment with no manifest, the declared format with one, and a refusal for a format no plugin spells" {
  manifest__present() { @false __manifest__present__out; println "$__manifest__present__out"; }
  assert_equal "$(versions__format)" increment

  declare_format counter
  assert_equal "$(versions__format)" counter

  declare_format tier
  run versions__format
  assert_failure
  assert_output --partial "Unknown version_format: tier"
}

@test "increment: reads the tier then its count, and nothing else" {
  run versions__format__call increment is dev.9
  assert_success
  run versions__format__call increment is 9.dev
  assert_failure
  run versions__format__call increment is dev
  assert_failure
  run versions__format__call increment is dev.
  assert_failure
  run versions__format__call increment is dev.9.1
  assert_failure

  assert_equal "$(versions__format__call increment tier rc.3)" rc
  assert_equal "$(versions__format__call increment count rc.3)" 3
  assert_equal "$(versions__format__call increment name rc 3)" rc.3
  assert_equal "$(versions__format__call increment name rc "")" rc
}

@test "increment: ranks by the tier's place, then the count, above the counter format, a batch in order" {
  run versions__format__call increment order < <(printf '%s\n' beta.2 dev.12 nightly.1)
  assert_success
  assert_line --index 0 1.0000000002.0000000002
  assert_line --index 1 1.0000000000.0000000012
  assert_line --index 2 1.0000000000.0000000001
  assert_equal "${#lines[@]}" 3
}

@test "increment: a plan opens a series at its first count, moves it one count on, and gravitates to the next dev" {
  assert_equal "$(versions__format__call increment open alpha)" alpha.1
  assert_equal "$(versions__format__call increment bump alpha 2)" alpha.3
  assert_equal "$(versions__format__call increment dev 2.0.0 dev 5)" dev.6

  make_tagged_commit "2.0.0-dev.3"
  make_tagged_commit "v2.0.0-dev.7"
  make_tagged_commit "2.0.0-alpha.1"
  assert_equal "$(versions__format__call increment dev 2.0.0 alpha 1)" dev.8
  assert_equal "$(versions__format__call increment dev 2.1.0 rc 2)" dev.1
}

@test "increment: the next tag of a version on a tier counts that tier's tags alone, in either form" {
  make_tagged_commit "1.2.0-dev.1"
  make_tagged_commit "v1.2.0-dev.3"
  make_tagged_commit "1.2.0-alpha.9"

  assert_equal "$(versions__format__call increment tag 1.2.0 dev)" 1.2.0-dev.4
  assert_equal "$(versions__format__call increment tag 1.2.0 beta)" 1.2.0-beta.1
  assert_equal "$(versions__format__call increment tag 1.3.0 dev)" 1.3.0-dev.1
}

@test "increment: leaves the trunk's name to the release job" {
  assert_equal "$(kinds__answers version_format increment trunk)" false

  declare_format increment
  assert_equal "$(versions__format__has_trunk_name)" false
  run versions__format__trunk_name 1.2.0 dev
  assert_failure
  assert_output --partial "increment does not answer trunk"
}

@test "counter: reads the count then the tier, or the tier alone, and nothing else" {
  run versions__format__call counter is 9.dev
  assert_success
  run versions__format__call counter is dev
  assert_success
  run versions__format__call counter is dev.9
  assert_failure
  run versions__format__call counter is 9
  assert_failure
  run versions__format__call counter is 9.dev.1
  assert_failure
  run versions__format__call counter is .dev
  assert_failure

  assert_equal "$(versions__format__call counter tier 3.rc)" rc
  assert_equal "$(versions__format__call counter count 3.rc)" 3
  assert_equal "$(versions__format__call counter tier dev)" dev
  assert_equal "$(versions__format__call counter count dev)" ""
  assert_equal "$(versions__format__call counter name rc 3)" 3.rc
  assert_equal "$(versions__format__call counter name dev "")" dev
}

@test "counter: ranks by the counter alone, a tier alone above every counted part, below the increment format, a batch in order" {
  run versions__format__call counter order < <(printf '%s\n' 3.alpha 12.dev dev rc)
  assert_success
  assert_line --index 0 0.0000000003.0000000000
  assert_line --index 1 0.0000000012.0000000000
  assert_line --index 2 0.9999999999.0000000000
  assert_line --index 3 0.9999999999.0000000003
  assert_equal "${#lines[@]}" 4
}

@test "counter: a plan writes the tier alone, opening, moving or gravitating, the count being the tags' to give" {
  assert_equal "$(versions__format__call counter open alpha)" alpha
  assert_equal "$(versions__format__call counter bump alpha 3)" alpha
  assert_equal "$(versions__format__call counter bump dev "")" dev
  assert_equal "$(versions__format__call counter dev 2.0.0 alpha 3)" dev
  assert_equal "$(versions__format__call counter dev 2.0.0 dev "")" dev
}

@test "counter: the next tag of a version carries one past its highest counter whatever the tiers, in either form" {
  make_tagged_commit "1.2.0-1.dev"
  make_tagged_commit "v1.2.0-3.alpha"
  make_tagged_commit "1.2.0-2.dev"
  make_tagged_commit "1.2.0-dev.9"
  make_tagged_commit "1.3.0-7.dev"

  assert_equal "$(versions__format__call counter tag 1.2.0 dev)" 1.2.0-4.dev
  assert_equal "$(versions__format__call counter tag 1.2.0 rc)" 1.2.0-4.rc
  assert_equal "$(versions__format__call counter tag 1.4.0 dev)" 1.4.0-1.dev
}

@test "counter: the trunk holds the tier alone, a name no tag carries" {
  assert_equal "$(versions__format__call counter trunk 0.67.0 dev)" 0.67.0-dev

  declare_format counter
  assert_equal "$(versions__format__has_trunk_name)" true
  assert_equal "$(versions__format__trunk_name 0.67.0 dev)" 0.67.0-dev

  make_tagged_commit "0.67.0-3.alpha"
  assert_equal "$(versions__format__tag_name 0.67.0 dev)" 0.67.0-4.dev
}
