#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

# Writes <content> to a uniquely named fixture under the test tmpdir and echoes
# its path, so each case gets a file the linters will treat as shell source.
fixture() {
  __fixture__path="$BATS_TEST_TMPDIR/${1}"
  mkdir -p "$(dirname "$__fixture__path")"
  cat > "$__fixture__path"
  printf '%s' "$__fixture__path"
}

# Like fixture, but outside any directory named "test": BATS_TEST_TMPDIR sits at
# <run tmpdir>/test/<n>, and cli/lint skips test paths, so a fixture
# written there would be silently dropped and the assertion would pass vacuously.
cli_fixture() {
  __cli_fixture__path="$BATS_RUN_TMPDIR/structs-lint-booleans-cli/$BATS_TEST_NUMBER/${1}"
  mkdir -p "$(dirname "$__cli_fixture__path")"
  cat > "$__cli_fixture__path"
  printf '%s' "$__cli_fixture__path"
}

# Stands up a throwaway git repo containing <file> committed with <baseline>
# content, then stages <staged> content over it, and points PROJ at the repo so
# the staged scanners read its index. Sets STAGED_FILE to the repo-relative path.
#
# Call this as a plain command, never inside $(...): it has to assign PROJ in the
# caller's shell, and a command substitution would discard that.
stage_over_baseline() {
  STAGED_FILE="$1"
  PROJ="$BATS_TEST_TMPDIR/repo"

  mkdir -p "$PROJ"
  git -C "$PROJ" init --quiet
  git -C "$PROJ" config user.email lint@example.com
  git -C "$PROJ" config user.name Lint

  printf '%s\n' "$2" > "$PROJ/$STAGED_FILE"
  git -C "$PROJ" add "$STAGED_FILE"
  git -C "$PROJ" commit --quiet -m baseline

  printf '%s\n' "$3" > "$PROJ/$STAGED_FILE"
  git -C "$PROJ" add "$STAGED_FILE"
}

@test "boolean literals: flags a printed true in a case arm" {
  __f="$(fixture case_arm.sh <<'FIX'
matches() {
  case "$1" in
    $2) printf 'true\n' ;;
    *) printf 'false\n' ;;
  esac
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  assert_output --partial "$__f:4:"
  assert_output --partial "@true or @false"
}

@test "boolean literals: flags every spelling of a printed boolean" {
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

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_failure
  for __line in 2 3 4 5 6 7 8; do
    assert_output --partial "$__f:$__line:"
  done
}

@test "boolean literals: flags a && / || predicate on one line" {
  __f="$(fixture and_or.sh <<'FIX'
is_y() {
  [ "$1" = y ] && printf 'true\n' || printf 'false\n'
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
  assert_output --partial "@succeeds <command>"
}

@test "boolean literals: accepts the constructors and @succeeds" {
  __f="$(fixture constructors.sh <<'FIX'
is_y() {
  @succeeds [ "$1" = y ]
}
always() {
  @true
}
never() {
  @false
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: ignores words that merely contain true or false" {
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

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: skips heredoc bodies, where a literal is documentation" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
Prints true when ready. Callers used to write printf 'true\n' by hand.
DOC
ready() {
  @true
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: an allow marker exempts its own line" {
  __f="$(fixture marked.sh <<'FIX'
write_flag() {
  printf 'true\n' > "$1"  # structs-lint: allow -- a config value, not a struct boolean
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: leaves a branch body to the branch check" {
  __f="$(fixture branch_body.sh <<'FIX'
is_y() {
  if [ "$1" = y ]; then
    printf 'true\n'
  else
    printf 'false\n'
  fi
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: skips the structs module, where the literal is the backend" {
  __f="$(fixture lib/structs/api.sh <<'FIX'
@true() {
  printf 'true\n'
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean literals: skips the pre-API interpreter/builtins layer (OPS-236)" {
  __f="$(fixture interpreter/dispatch.sh <<'FIX'
is_set() {
  printf 'true\n'
}
FIX
)"

  run structs_lint_no_boolean_literals "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean branches: reports a five-line if/else once, at the if line" {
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

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_failure
  assert_line --index 0 "$__f:2:  if [ \"\$1\" = y ]; then"
  refute_output --partial "$__f:3:"
  refute_output --partial "$__f:5:"
  assert_output --partial "@succeeds <condition>"
}

@test "boolean branches: flags an if/else on one line" {
  __f="$(fixture one_line.sh <<'FIX'
is_y() {
  if [ "$1" = y ]; then printf 'true\n'; else printf 'false\n'; fi
}
FIX
)"

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "boolean branches: flags a then branch that prints and returns early" {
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

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:"
}

@test "boolean branches: flags then and else spelled on their own lines" {
  __f="$(fixture own_lines.sh <<'FIX'
is_y() {
  if [ "$1" = y ]
  then printf 'true\n'
  else printf 'false\n'
  fi
}
FIX
)"

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:2:  if [ \"\$1\" = y ]"
}

@test "boolean branches: anchors a nested predicate to its own if" {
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

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
  refute_output --partial "$__f:2:"
}

@test "boolean branches: accepts branches that use the constructors" {
  __f="$(fixture constructors.sh <<'FIX'
is_y() {
  if [ "$1" = y ]; then
    @true
  else
    @false
  fi
}
FIX
)"

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean branches: leaves a literal outside a branch to the literal check" {
  __f="$(fixture case_arm.sh <<'FIX'
matches() {
  case "$1" in
    $2) printf 'true\n' ;;
    *) printf 'false\n' ;;
  esac
}
FIX
)"

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean branches: an allow marker above the if exempts the whole shape" {
  __f="$(fixture marked.sh <<'FIX'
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

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "boolean branches: skips heredoc bodies" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
The old shape:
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

  run structs_lint_no_boolean_branches "$(@obj)" "$__f"
  assert_success
  assert_output ""
}

@test "staged: flags a predicate whose lines were added" {
  stage_over_baseline mod.sh 'build() {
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

  run structs_lint_no_boolean_branches "$(@obj '.added_only' true)" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:5:  if test -d /tmp; then'
}

@test "staged: ignores a pre-existing predicate on untouched lines" {
  stage_over_baseline mod.sh 'has_tmp() {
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

  run structs_lint_no_boolean_branches "$(@obj '.added_only' true)" "$STAGED_FILE"
  assert_success
  assert_output ""
}

@test "staged: flags a literal introduced on an added line" {
  stage_over_baseline mod.sh 'build() {
  printf x
}' 'build() {
  printf x
  echo true
}'

  run structs_lint_no_boolean_literals "$(@obj '.added_only' true)" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:3:  echo true'
}

@test "cli: --check boolean-literals ignores a predicate shape" {
  __f="$(cli_fixture only_branch.sh <<'FIX'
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
  assert_success
}

@test "cli: --check boolean-branches ignores a bare literal" {
  __f="$(cli_fixture only_literal.sh <<'FIX'
always() {
  printf 'true\n'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check boolean-branches "$__f"
  assert_success
}

@test "cli: both checks run over a file carrying both shapes" {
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

  run "$SHELLOPS_DIR/cli/lint" --check boolean-literals --check boolean-branches "$__f"
  assert_failure
  assert_output --partial "Hand-spelled true and false are not allowed"
  assert_output --partial "is a predicate spelled by hand"
}

@test "cli: the tracked tree is clean under both checks" {
  run env PROJ="$SHELLOPS_DIR" "$SHELLOPS_DIR/cli/lint" --check boolean-literals --check boolean-branches
  assert_success
}
