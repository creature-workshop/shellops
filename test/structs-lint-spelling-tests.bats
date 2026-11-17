#!/usr/bin/env bats
# The spelling-tests check: a value held to a spelling by hand, a case arm
# whose pattern runs a character class across the value, a grep handed an
# anchored pattern and no file, or a bash =~ against an anchored regex, is a
# type written by hand. A class over one character, a glob without a class
# and a grep over a file pass; a type plugin's own is method is exempt; heredoc
# bodies never count; the allow marker exempts a line; and the staged mode
# reports only lines the diff added.
# shellcheck disable=SC2016  # the staged fixtures are source text, expanded nowhere

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "flags a case arm holding a range or a negation across the value, in each spelling, and not one over a single character, listed punctuation, an escaped bracket or a plain glob" {
  __f="$(fixture arms.sh <<'FIX'
is_count() {
  case "$1" in
    *[!0-9]*) return 1 ;;
    [0-9]*) return 0 ;;
    '' | -* | *[!A-Za-z0-9_-]*) return 1 ;;
    [Yy]) return 0 ;;
    *[',;:']*) return 0 ;;
    \[*dependencies*\]*) return 0 ;;
    --*) return 0 ;;
    *.sh) return 0 ;;
  esac
}
FIX
)"

  @obj empty
  run structs__lint__no_spelling_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  assert_output --partial "$__f:4:"
  assert_output --partial "$__f:5:"
  refute_output --partial "$__f:6:"
  refute_output --partial "$__f:7:"
  refute_output --partial "$__f:8:"
  refute_output --partial "$__f:9:"
  refute_output --partial "$__f:10:"
}

@test "flags a grep handed a pattern anchored at both ends and no file, piped or continued, and not a grep over a file or anchored at one end" {
  __f="$(fixture greps.sh <<'FIX'
is_semver() {
  printf '%s' "$1" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'
}
stable_versions() {
  list_versions \
    | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
    | head -1
}
has_section() {
  grep -q "^\[$1\]$" "$2"
}
trailing() {
  printf '%s' "$1" | grep -q 'x$'
}
FIX
)"

  @obj empty
  run structs__lint__no_spelling_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:6:"
  refute_output --partial "$__f:10:"
  refute_output --partial "$__f:13:"
}

@test "flags a bash =~ against an anchored regex" {
  __f="$(fixture match.sh <<'FIX'
is_port() {
  [[ "$1" =~ ^[0-9]+$ ]]
}
FIX
)"

  @obj empty
  run structs__lint__no_spelling_tests "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "a type plugin's own is method is exempt, and heredoc bodies never count" {
  __plugin="$(fixture celsius.type.op.sh <<'FIX'
@type.celsius() {
  celsius_is() {
    case "$1" in
      *[!0-9]*) return 1 ;;
    esac
  }
}
FIX
)"
  __doc="$(fixture doc.sh <<'FIX'
: <<'DOC'
Refuses a value spelled *[!0-9]*) or one grep -Eq '^x$' rejects.
DOC
count() {
  printf '%s\n' "$1"
}
FIX
)"

  @obj empty
  run structs__lint__no_spelling_tests "$empty" "$__plugin" "$__doc"
  assert_success
}

@test "an allow marker on or within three lines above the line exempts it" {
  __f="$(fixture allow.sh <<'FIX'
answer() {
  case "$1" in
    # structs-lint: allow -- a word is a choice, not a spelling
    [a-z]*) return 0 ;;
  esac
}
count() {
  case "$1" in
    *[!0-9]*) return 1 ;;
  esac
}
FIX
)"

  @obj empty
  run structs__lint__no_spelling_tests "$empty" "$__f"
  assert_failure
  refute_output --partial "$__f:4:"
  assert_output --partial "$__f:9:"
}

@test "staged: flags a line the diff added and ignores a pre-existing one" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'is_count() {
  case "$1" in
    *[!0-9]*) return 1 ;;
  esac
}' 'is_count() {
  case "$1" in
    *[!0-9]*) return 1 ;;
    [0-9]*) return 0 ;;
  esac
}'

  @obj added_only '.added_only' true
  run structs__lint__no_spelling_tests "$added_only" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:4:    [0-9]*) return 0 ;;'
  refute_output --partial 'mod.sh:3:'
}

@test "cli: the check is registered, listed with its rule, and runs by name" {
  __f="$(cli_fixture arms.sh <<'FIX'
is_count() {
  case "$1" in
    *[!0-9]*) return 1 ;;
  esac
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --list
  assert_output --partial "spelling-tests"
  run "$SHELLOPS_DIR/cli/lint" --check spelling-tests "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  assert_output --partial "type written by hand"
}
