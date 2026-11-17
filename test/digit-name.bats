#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/naming/check.sh"
}

@test "digit-name: flags an assignment whose name contains a digit" {
  __file="$(fixture counted.sh <<'FIX'
build() {
  __coverage__merge_file__get_7="$(merge "$1")"
  printf '%s\n' "$__coverage__merge_file__get_7"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_failure
  assert_output --partial "a variable or register name contains a digit"
}

@test "digit-name: flags a register used with a dollar and with braces" {
  __file="$(fixture used.sh <<'FIX'
build() {
  printf '%s\n' "$__get_7"
  printf '%s\n' "${__labels__plan__arr_5}"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_failure
  assert_output --partial "used.sh:2:"
  assert_output --partial "used.sh:3:"
}

@test "digit-name: a digit in the module or the function name stays" {
  __file="$(fixture headed.sh <<'FIX'
build() {
  __likec4__export__dir="$1"
  __markdown__h1__doc="$2"
  __bump__apply_pre10_ceiling__level="$3"
  printf '%s\n' "$__likec4__export__dir" "$__markdown__h1__doc" "$__bump__apply_pre10_ceiling__level"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: a positional parameter and a name with no digit stay" {
  __file="$(fixture plain.sh <<'FIX'
build() {
  printf '%s %s\n' "$1" "${12}"
  __coverage__merge_file__path="$(merge "$1")"
  printf '%s\n' "$__coverage__merge_file__path"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: a digit in a string or a comment is not a name" {
  __file="$(fixture prose.sh <<'FIX'
build() {
  # the migration wrote __get_7="$path", which this line only mentions
  printf '%s\n' "x86_64-unknown-linux-gnu"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: an assignment inside single quotes is text" {
  __file="$(fixture quoted.sh <<'FIX'
build() {
  printf 'set len=%s sha256=%s scheme=%s' "$path"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: an allow on the line or within the three lines above keeps the name" {
  __file="$(fixture kept.sh <<'FIX'
build() {
  # digit-name-check: allow -- the triple names the x86 architecture
  __homebrew__triple_darwin_x86="x86_64-apple-darwin"
  printf '%s\n' "$__homebrew__triple_darwin_x86"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: a name in a heredoc body is documentation, not a variable" {
  __file="$(fixture noted.sh <<'FIX'
:<<'DOC'
__coverage__merge_file__get_7="$(merge "$1")"
DOC
build() {
  printf '%s\n' "$1"
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_success
}

@test "digit-name: export, unset and for name a variable too" {
  __file="$(fixture bound.sh <<'FIX'
build() {
  export __count_2
  unset __count_3
  for __index_4 in one two; do
    printf '%s\n' "$__index_4"
  done
}
FIX
)"

  @obj opts
  run naming__check__no_digit "$opts" "$__file"
  assert_failure
  assert_output --partial "bound.sh:2:"
  assert_output --partial "bound.sh:3:"
  assert_output --partial "bound.sh:4:"
}
