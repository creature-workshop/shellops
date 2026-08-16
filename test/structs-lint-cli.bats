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
# <run tmpdir>/test/<n>, and cli/structs-lint skips test paths, so a fixture
# written there would be silently dropped and the assertion would pass vacuously.
cli_fixture() {
  __cli_fixture__path="$BATS_RUN_TMPDIR/structs-lint-cli/$BATS_TEST_NUMBER/${1}"
  mkdir -p "$(dirname "$__cli_fixture__path")"
  cat > "$__cli_fixture__path"
  printf '%s' "$__cli_fixture__path"
}

# ==========================================================================
# structs_lint_no_empty_literals -- flags bare literals
# ==========================================================================

@test "empty literals: flags a bare [] assignment" {
  __f="$(fixture bare_arr.sh <<'FIX'
build() {
  acc='[]'
  printf '%s' "$acc"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
  assert_output --partial "acc='[]'"
  assert_output --partial "@arr for an array, @obj for an object"
}

@test "empty literals: flags a bare {} assignment in either quote style" {
  __f="$(fixture bare_obj.sh <<'FIX'
build() {
  single='{}'
  double="{}"
  printf '%s%s' "$single" "$double"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
  assert_output --partial "single='{}'"
  assert_output --partial 'double="{}"'
}

@test "empty literals: flags a literal {} seed passed to @set" {
  __f="$(fixture set_seed.sh <<'FIX'
build() {
  @set '{}' '.name' "$1"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
  assert_output --partial "@set '{}'"
}

@test "empty literals: flags a literal fallback argument to @get" {
  __f="$(fixture get_default.sh <<'FIX'
read_items() {
  @get "$1" '.items' '[]'
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
  assert_output --partial "'.items' '[]'"
}

@test "empty literals: flags a literal spelled with inner whitespace" {
  __f="$(fixture spaced.sh <<'FIX'
build() {
  acc='[ ]'
  printf '%s' "$acc"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
}

@test "empty literals: reports the offending file and line number" {
  __f="$(fixture located.sh <<'FIX'
#!/bin/sh
build() {
  acc='{}'
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
}

# ==========================================================================
# structs_lint_no_empty_literals -- accepts the constructors and non-literals
# ==========================================================================

@test "empty literals: accepts the @obj / @arr constructors" {
  __f="$(fixture constructors.sh <<'FIX'
build() {
  empty_obj="$(@obj)"
  empty_arr="$(@arr)"
  seeded="$(@obj '.name' "$1")"
  printf '%s%s%s' "$empty_obj" "$empty_arr" "$seeded"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: ignores a non-empty literal" {
  __f="$(fixture non_empty.sh <<'FIX'
build() {
  seeded='{"a":1}'
  list='[1,2]'
  printf '%s%s' "$seeded" "$list"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: ignores [] as a type-spec suffix, not an empty array" {
  __f="$(fixture type_spec.sh <<'FIX'
strip_array_suffix() {
  case "$1" in
    *'[]') base="${1%'[]'}" ;;
    *) base="$1" ;;
  esac
  printf '%s' "$base"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: ignores a literal inside a jq filter string" {
  __f="$(fixture jq_filter.sh <<'FIX'
build() {
  @jq "$1" '.items // []'
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# structs_lint_no_empty_literals -- exemptions
# ==========================================================================

@test "empty literals: skips heredoc bodies, where a literal is documentation" {
  __f="$(fixture prose.sh <<'FIX'
: <<'DOC'
Falls back to "{}" for an unknown runner, and the legacy "[]" becomes "{}".
DOC
build() {
  printf '%s' "$(@obj)"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: an allow marker exempts its own line" {
  __f="$(fixture marked_inline.sh <<'FIX'
build() {
  acc='{}'  # structs-lint: allow -- backend representation on purpose
  printf '%s' "$acc"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: an allow marker exempts the next three lines" {
  __f="$(fixture marked_above.sh <<'FIX'
build() {
  # structs-lint: allow -- the backend's own representation
  first='{}'
  second='[]'
  printf '%s%s' "$first" "$second"
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: skips the structs module, where the literal is the backend" {
  __f="$(fixture lib/structs/api.sh <<'FIX'
@obj() {
  printf '%s\n' '{}'
}
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: skips .jq script files" {
  __f="$(fixture filter.jq <<'FIX'
def empty_bucket: {};
FIX
)"

  run structs_lint_no_empty_literals "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: skips the pre-API interpreter/builtins layer (OPS-236)" {
  __interp="$(fixture interpreter/dispatch.sh <<'FIX'
reset_result() {
  __current_result='{}'
}
FIX
)"
  __builtin="$(fixture builtins/object.op.sh <<'FIX'
default_object() {
  printf '%s\n' '{}'
}
FIX
)"

  run structs_lint_no_empty_literals "$__interp" "$__builtin"
  assert_success
  assert_output ""
}

# ==========================================================================
# structs_lint_no_empty_literals_staged -- the --added-only pre-commit mode
# ==========================================================================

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

@test "staged: flags a literal introduced on an added line" {
  stage_over_baseline mod.sh 'build() {
  printf x
}' 'build() {
  printf x
  extra="{}"
}'

  run structs_lint_no_empty_literals_staged "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:3:  extra="{}"'
}

@test "staged: ignores a pre-existing literal on an untouched line" {
  stage_over_baseline mod.sh 'build() {
  acc="{}"
}' 'build() {
  acc="{}"
  printf x
}'

  run structs_lint_no_empty_literals_staged "$STAGED_FILE"
  assert_success
  assert_output ""
}

@test "staged: ignores an added heredoc line that merely documents a literal" {
  stage_over_baseline mod.sh 'build() {
  printf x
}' ': <<DOC
Falls back to "{}" for an unknown runner.
DOC
build() {
  printf x
}'

  run structs_lint_no_empty_literals_staged "$STAGED_FILE"
  assert_success
  assert_output ""
}

# ==========================================================================
# structs_lint_no_raw_jq -- unchanged behavior, and still polices the layer
# that the empty-literal check exempts
# ==========================================================================

@test "raw jq: flags a raw jq call in command position" {
  __f="$(fixture raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"

  run structs_lint_no_raw_jq "$__f"
  assert_failure
  assert_output --partial "jq -r"
}

@test "raw jq: accepts the @jq escape hatch" {
  __f="$(fixture hatch.sh <<'FIX'
read_name() {
  @jq "$1" '.name'
}
FIX
)"

  run structs_lint_no_raw_jq "$__f"
  assert_success
  assert_output ""
}

@test "raw jq: still reports the interpreter layer the literal check exempts" {
  __f="$(fixture interpreter/typed_io.sh <<'FIX'
read_field() {
  jq -cr ".$1" <<< "$__current_result"
}
FIX
)"

  run structs_lint_no_raw_jq "$__f"
  assert_failure
  assert_output --partial "jq -cr"
}

# ==========================================================================
# cli/structs-lint -- check selection
# ==========================================================================

@test "cli: --check rejects an unknown check name" {
  run "$SHELLOPS_DIR/cli/structs-lint" --check bogus
  assert_failure
  assert_output --partial "Unknown --check name: 'bogus'"
  assert_output --partial "raw-jq empty-literals"
}

@test "cli: --check empty-literals ignores a raw jq violation" {
  __f="$(cli_fixture only_raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/structs-lint" --check empty-literals "$__f"
  assert_success
}

@test "cli: --check raw-jq ignores an empty-literal violation" {
  __f="$(cli_fixture only_literal.sh <<'FIX'
build() {
  acc='{}'
  printf '%s' "$acc"
}
FIX
)"

  run "$SHELLOPS_DIR/cli/structs-lint" --check raw-jq "$__f"
  assert_success
}

@test "cli: with no --check, both checks run and both are reported" {
  __f="$(cli_fixture both.sh <<'FIX'
build() {
  acc='{}'
  printf '%s' "$acc" | jq -r '.'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/structs-lint" "$__f"
  assert_failure
  assert_output --partial "Raw jq/opx is not allowed"
  assert_output --partial "Bare empty array and object literals are not allowed"
}

@test "cli: skips files that are not shell sources" {
  __f="$(cli_fixture notes.md <<'FIX'
An empty object is written `{}` in JSON.
FIX
)"

  run "$SHELLOPS_DIR/cli/structs-lint" "$__f"
  assert_success
  assert_output ""
}

@test "cli: skips test sources, which use literals as fixtures" {
  __f="$(cli_fixture test/some_helper.sh <<'FIX'
build() {
  acc='{}'
  printf '%s' "$acc"
}
FIX
)"

  run "$SHELLOPS_DIR/cli/structs-lint" "$__f"
  assert_success
  assert_output ""
}

# ==========================================================================
# discovery
# ==========================================================================

@test "discover_files: skips git-ignored directories" {
  source "$SHELLOPS_DIR/cli/structs-lint"

  __repo="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$__repo/cli" "$__repo/junk"
  git -C "$__repo" init -q
  git -C "$__repo" config user.email t@example.com
  git -C "$__repo" config user.name tester
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/cli/ok"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__repo/junk/stale"
  printf 'junk/\n' > "$__repo/.gitignore"
  git -C "$__repo" add cli/ok .gitignore
  git -C "$__repo" commit -qm init

  PROJ="$__repo" run discover_files
  assert_success
  assert_output --partial "/cli/ok"
  refute_output --partial "junk"
}
