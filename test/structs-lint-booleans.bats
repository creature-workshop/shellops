#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "flags a printed true in a case arm, on its own line" {
  __f="$(fixture case_arm.sh <<'FIX'
matches() {
  case "$1" in
    $2) printf 'true\n' ;;
    *) printf 'false\n' ;;
  esac
}
FIX
)"

  @obj at1
  run __structs__lint__no_boolean_literals "$at1" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  assert_output --partial "$__f:4:"
}

@test "flags every spelling of a printed boolean" {
  __f="$(fixture spellings.sh <<'FIX'
answers() {
  printf "true\n"
  printf 'false'
  printf '%s\n' true
  printf '%s' "false"
  echo true
  echo -n 'false'
  printf 'true\n' >&2
}
FIX
)"

  @obj at2
  run __structs__lint__no_boolean_literals "$at2" "$__f"
  assert_failure
  for __line in 2 3 4 5 6 7 8; do
    assert_output --partial "$__f:$__line:"
  done
}

@test "flags a && / || predicate on one line" {
  __f="$(fixture and_or.sh <<'FIX'
is_y() {
  [ "$1" = y ] && printf 'true\n' || printf 'false\n'
}
FIX
)"

  @obj at3
  run __structs__lint__no_boolean_literals "$at3" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "reports a five-line if/else once, at the if line" {
  __f="$(fixture five_line.sh <<'FIX'
is_y() {
  if [ "$1" = y ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}
FIX
)"

  @obj at4
  run __structs__lint__no_boolean_literals "$at4" "$__f"
  assert_failure
  assert_line --index 0 "$__f:2:  if [ \"\$1\" = y ]; then"
  refute_output --partial "$__f:3:"
  refute_output --partial "$__f:5:"
}

@test "flags an if/else on one line" {
  __f="$(fixture one_line.sh <<'FIX'
is_y() {
  if [ "$1" = y ]; then printf 'true\n'; else printf 'false\n'; fi
}
FIX
)"

  @obj at5
  run __structs__lint__no_boolean_literals "$at5" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "flags a then branch that prints and returns early, at its if" {
  __f="$(fixture early_return.sh <<'FIX'
has_value() {
  if [ -z "$1" ]; then
    printf 'false\n'
    return 0
  fi
  @true
}
FIX
)"

  @obj at6
  run __structs__lint__no_boolean_literals "$at6" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  refute_output --partial "$__f:3:"
}

@test "flags then and else spelled on their own lines" {
  __f="$(fixture own_lines.sh <<'FIX'
is_y() {
  if [ "$1" = y ]
  then printf 'true\n'
  else printf 'false\n'
  fi
}
FIX
)"

  @obj at7
  run __structs__lint__no_boolean_literals "$at7" "$__f"
  assert_failure
  assert_output --partial "$__f:2:  if [ \"\$1\" = y ]"
}

@test "anchors a nested predicate to its own if" {
  __f="$(fixture nested.sh <<'FIX'
both() {
  if [ -n "$1" ]; then
    if [ "$1" = y ]; then
      printf 'true\n'
    else
      printf 'false\n'
    fi
  fi
}
FIX
)"

  @obj at8
  run __structs__lint__no_boolean_literals "$at8" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  refute_output --partial "$__f:2:"
}

@test "accepts the constructors and @succeeds, in branches too" {
  __f="$(fixture constructors.sh <<'FIX'
is_y() {
  @succeeds [ "$1" = y ]
}
also_y() {
  if [ "$1" = y ]; then
    @true
  else
    @false
  fi
}
FIX
)"

  @obj at9
  run __structs__lint__no_boolean_literals "$at9" "$__f"
  assert_success
  assert_output ""
}

@test "ignores words that merely contain true or false" {
  __f="$(fixture near_misses.sh <<'FIX'
report() {
  printf 'trueish\n'
  printf '%s\n' "$true_value"
  printf '%s\n' "$(@true)"
  log "true"
  falsely=true
  printf 'is %s\n' true
}
FIX
)"

  @obj at10
  run __structs__lint__no_boolean_literals "$at10" "$__f"
  assert_success
  assert_output ""
}

@test "skips heredoc bodies, where a literal or a shape is documentation" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
The old shape, printf 'true\n' by hand:
  if [ "$1" = y ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
DOC
is_y() {
  @succeeds [ "$1" = y ]
}
FIX
)"

  @obj at11
  run __structs__lint__no_boolean_literals "$at11" "$__f"
  assert_success
  assert_output ""
}

@test "an allow marker exempts its own line" {
  __f="$(fixture marked.sh <<'FIX'
write_flag() {
  printf 'true\n' > "$1"  # structs-lint: allow -- a config value, not a struct boolean
}
FIX
)"

  @obj at12
  run __structs__lint__no_boolean_literals "$at12" "$__f"
  assert_success
  assert_output ""
}

@test "an allow marker above the if exempts the whole shape" {
  __f="$(fixture marked_shape.sh <<'FIX'
is_y() {
  # structs-lint: allow -- kept for the example in the docs
  if [ "$1" = y ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}
FIX
)"

  @obj at13
  run __structs__lint__no_boolean_literals "$at13" "$__f"
  assert_success
  assert_output ""
}

@test "skips the structs module, where the literal is the backend" {
  __f="$(fixture lib/structs/api.sh <<'FIX'
@true() {
  printf 'true\n'
}
FIX
)"

  @obj at14
  run __structs__lint__no_boolean_literals "$at14" "$__f"
  assert_success
  assert_output ""
}

@test "skips the pre-API interpreter/builtins layer (OPS-236)" {
  __f="$(fixture interpreter/dispatch.sh <<'FIX'
is_set() {
  printf 'true\n'
}
FIX
)"

  @obj at15
  run __structs__lint__no_boolean_literals "$at15" "$__f"
  assert_success
  assert_output ""
}

@test "staged: flags a literal introduced on an added line" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'build() {
  printf x
}' 'build() {
  printf x
  echo true
}'

  @obj at16 '.added_only' true
  run __structs__lint__no_boolean_literals "$at16" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:3:  echo true'
}

@test "staged: flags a predicate whose lines were added, at its if" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'build() {
  printf x
}' 'build() {
  printf x
}
has_tmp() {
  if test -d /tmp; then
    printf "true\n"
  else
    printf "false\n"
  fi
}'

  @obj at17 '.added_only' true
  run __structs__lint__no_boolean_literals "$at17" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:5:  if test -d /tmp; then'
}

@test "staged: ignores a pre-existing predicate on untouched lines" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'has_tmp() {
  if test -d /tmp; then
    printf "true\n"
  else
    printf "false\n"
  fi
}' 'has_tmp() {
  if test -d /tmp; then
    printf "true\n"
  else
    printf "false\n"
  fi
}
build() {
  printf x
}'

  @obj at18 '.added_only' true
  run __structs__lint__no_boolean_literals "$at18" "$STAGED_FILE"
  assert_success
  assert_output ""
}

@test "cli: --check boolean-literals reports the check's own headline" {
  __f="$(cli_fixture both.sh <<'FIX'
always() {
  printf 'true\n'
}
is_y() {
  if [ "$1" = y ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check boolean-literals "$__f"
  assert_failure
  assert_output --partial "A boolean answer is @true, @false or @succeeds"
  assert_output --partial "$__f:2:"
  assert_output --partial "$__f:5:"
}

@test "cli: the tracked tree is clean" {
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/lint" --check boolean-literals
  assert_success
}
