#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/bytes/lint/_posix_tools.sh"
}

@test "bytes__lint__no_posix_stand_ins: flags a call to each of base64, sha256sum and uuidgen, and names what replaces it" {
  __f="$(fixture calls.sh <<'FIX'
header() {
  printf '%s' "$1" | base64
  sum="$(sha256sum "$2")"
  uuidgen
}
FIX
)"

  @obj empty
  run bytes__lint__no_posix_stand_ins "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:2: base64 is not a POSIX tool; bytes__base64"
  assert_output --partial "$__f:3: sha256sum is not a POSIX tool; digest__sha256"
  assert_output --partial "$__f:4: uuidgen is not a POSIX tool; random__uuid"
}

@test "bytes__lint__no_posix_stand_ins: passes a tool named in a comment, a heredoc, a string or a test for its presence" {
  __f="$(fixture named.sh <<'FIX'
: <<'FUN'
Prints the sum sha256sum would print.
  printf x | base64
FUN
sum() {
  # base64 is the encoding
  command -v sha256sum > /dev/null || error "no sha256sum on this host"
  digest__sha256
}
FIX
)"

  @obj empty
  run bytes__lint__no_posix_stand_ins "$empty" "$__f"
  assert_success
}

@test "bytes__lint__no_posix_stand_ins: passes a call marked allow on the line or within the three lines above" {
  __f="$(fixture allowed.sh <<'FIX'
sum() {
  # posix-tools-check: allow -- the archive is tens of megabytes
  sha256sum "$1"
  uuidgen # posix-tools-check: allow -- the caller needs the host's own
}
FIX
)"

  @obj empty
  run bytes__lint__no_posix_stand_ins "$empty" "$__f"
  assert_success
}

@test "bytes__lint__no_posix_stand_ins: flags a call more than three lines below an allow" {
  __f="$(fixture late.sh <<'FIX'
sum() {
  # posix-tools-check: allow -- only the next call
  sha256sum "$1"
  one
  two
  three
  sha256sum "$2"
}
FIX
)"

  @obj empty
  run bytes__lint__no_posix_stand_ins "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:7:"
  refute_output --partial "$__f:3:"
}
