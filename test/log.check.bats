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

  @obj at1
  run log__check__no_single_printf "$at1" "$__f"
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

  @obj at2
  run log__check__no_single_printf "$at2" "$__f"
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

  @obj at3
  run log__check__no_single_printf "$at3" "$__f"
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

  @obj at4
  run log__check__no_single_printf "$at4" "$__f"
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

  @obj at5
  run log__check__no_single_printf "$at5" "$__f"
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

  @obj at6
  run log__check__no_single_printf "$at6" "$__f"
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

  @obj at7
  run log__check__no_single_printf "$at7" "$__f"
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

  @obj at8
  run log__check__no_single_printf "$at8" "$__f"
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

  @obj at9
  run log__check__no_single_printf "$at9" "$__f"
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

  @obj at10
  run log__check__no_single_printf "$at10" "$__f"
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

  @obj at11
  run log__check__no_single_printf "$at11" "$__f"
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
