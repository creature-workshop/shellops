#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/log/check.sh"
}

@test "log__check__no_single_printf: flags printf '%s\\n' with one argument" {
  __f="$(fixture one.sh <<'FIX'
show() {
  printf '%s\n' "$1"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "println prints that line"
}

@test "log__check__no_single_printf: flags the double-quoted format" {
  __f="$(fixture quoted.sh <<'FIX'
show() {
  printf "%s\n" "$1"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "log__check__no_single_printf: a redirection and its target are not arguments" {
  __f="$(fixture redir.sh <<'FIX'
save() {
  printf '%s\n' "$1" > "$2" 2>/dev/null
  printf '%s\n' "$1" >&2
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:3:"
}

@test "log__check__no_single_printf: flags a printf inside a substitution" {
  __f="$(fixture sub.sh <<'FIX'
show() {
  value="$(printf '%s\n' "$1")"
  grep -vxF -f <(printf '%s\n' "$value")
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:3:"
}

@test "log__check__no_single_printf: flags the printf line when the pipe continues" {
  __f="$(fixture pipe.sh <<'FIX'
show() {
  printf '%s\n' "$1" \
    | wc -l
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  refute_output --partial "$__f:3:"
}

@test "log__check__no_single_printf: flags one argument continued onto the next line" {
  __f="$(fixture cont.sh <<'FIX'
show() {
  printf '%s\n' \
    "only"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "log__check__no_single_printf: accepts two arguments" {
  __f="$(fixture two.sh <<'FIX'
show() {
  printf '%s\n' "$1" "$2"
  printf '%s\n' \
    one \
    two
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "log__check__no_single_printf: accepts a format that is not one %s and a newline" {
  __f="$(fixture other.sh <<'FIX'
show() {
  printf '%s' "$1"
  printf '%s %s\n' "$1" "$2"
  printf -v saved '%s\n' "$1"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "log__check__no_single_printf: skips a heredoc and a comment" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
printf '%s\n' "$value" is the spelling println replaces.
DOC
show() {
  # printf '%s\n' "$1"
  println "$1"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "log__check__no_single_printf: an allow marker on the line keeps the call" {
  __f="$(fixture allow.sh <<'FIX'
show() {
  printf '%s\n' "$1"  # println-check: allow -- the verb is defined as this call
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "log__check__no_single_printf: an allow marker within three lines above keeps the call" {
  __f="$(fixture above.sh <<'FIX'
show() {
  # println-check: allow -- the wrapper has to stay a printf
  printf '%s\n' "$1"
}
FIX
)"

  run log__check__no_single_printf "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "cli: --check println reports the check's own headline" {
  __f="$(cli_fixture one.sh <<'FIX'
show() {
  printf '%s\n' "$1"
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check println "$__f"
  assert_failure
  assert_output --partial "A line printed with one argument is println"
}

@test "println: every first-party shell source is clean" {
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/lint" --check println
  assert_success
  assert_output ""
}
