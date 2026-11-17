#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  load helpers/lint_fixtures.bash
  source "$SHELLOPS_DIR/lib/structs/lint/api.sh"
}

@test "empty literals: flags a bare [] assignment" {
  __f="$(fixture bare_arr.sh <<'FIX'
build() {
  acc='[]'
  printf '%s' "$acc"
}
FIX
)"

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
  assert_failure
  assert_output --partial "acc='[]'"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
  assert_failure
  assert_output --partial "$__f:3:"
}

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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
  assert_success
  assert_output ""
}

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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "empty literals: skips .jq script files" {
  __f="$(fixture filter.jq <<'FIX'
def empty_bucket: {};
FIX
)"

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__interp" "$__builtin"
  assert_success
  assert_output ""
}

@test "staged: flags a literal introduced on an added line" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'build() {
  printf x
}' 'build() {
  printf x
  extra="{}"
}'

  @obj added_only '.added_only' true
  run __structs__lint__no_empty_literals "$added_only" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:3:  extra="{}"'
}

@test "staged: ignores a pre-existing literal on an untouched line" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'build() {
  acc="{}"
}' 'build() {
  acc="{}"
  printf x
}'

  @obj added_only '.added_only' true
  run __structs__lint__no_empty_literals "$added_only" "$STAGED_FILE"
  assert_success
  assert_output ""
}

@test "staged: ignores an added heredoc line that merely documents a literal" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'build() {
  printf x
}' ': <<DOC
Falls back to "{}" for an unknown runner.
DOC
build() {
  printf x
}'

  @obj added_only '.added_only' true
  run __structs__lint__no_empty_literals "$added_only" "$STAGED_FILE"
  assert_success
  assert_output ""
}

# __structs__lint__no_raw_jq polices the layer that the empty-literal check
# exempts.
@test "raw jq: flags a raw jq call in command position" {
  __f="$(fixture raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"

  @obj empty
  run __structs__lint__no_raw_jq "$empty" "$__f"
  assert_failure
  assert_output --partial "jq -r"
}

@test "raw jq: leaves a call of the jq verb to the jq-program check" {
  # jq-program-check: allow -- the sample is the call that the raw-jq check leaves alone
  __f="$(fixture hatch.sh <<'FIX'
read_name() {
  @jq "$1" '.name'
}
FIX
)"

  @obj empty
  run __structs__lint__no_raw_jq "$empty" "$__f"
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

  @obj empty
  run __structs__lint__no_raw_jq "$empty" "$__f"
  assert_failure
  assert_output --partial "jq -cr"
}

@test "cli: --check empty-literals ignores a raw jq violation" {
  __f="$(cli_fixture only_raw.sh <<'FIX'
read_name() {
  printf '%s' "$1" | jq -r '.name'
}
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check empty-literals "$__f"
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

  run "$SHELLOPS_DIR/cli/lint" --check raw-jq "$__f"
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

  run "$SHELLOPS_DIR/cli/lint" --check empty-literals --check raw-jq "$__f"
  assert_failure
  assert_output --partial "No raw jq or opx outside the structs API"
  assert_output --partial "Empty arrays and objects are built with @arr and @obj"
}

@test "cli: skips files that are not shell sources" {
  __f="$(cli_fixture notes.md <<'FIX'
An empty object is written `{}` in JSON.
FIX
)"

  run "$SHELLOPS_DIR/cli/lint" --check empty-literals --check raw-jq "$__f"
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

  run "$SHELLOPS_DIR/cli/lint" --check empty-literals --check raw-jq "$__f"
  assert_success
  assert_output ""
}

# shellcheck disable=SC2016  # the literal $(...) is the finding under test
@test "let in subshell: flags @let inside a command substitution" {
  __f="$(fixture let_subst.sh <<'FIX'
read_title() {
  title="$(@let "$1" __read_title__ title)"
  printf '%s' "$title"
}
FIX
)"

  @obj empty
  run __structs__lint__no_subshell_let "$empty" "$__f"
  assert_failure
  assert_output --partial 'title="$(@let "$1" __read_title__ title)"'
}

@test "let in subshell: flags @unlet on the right of a pipe" {
  __f="$(fixture let_pipe.sh <<'FIX'
release() {
  printf '' | @unlet __release__ a b
}
FIX
)"

  @obj empty
  run __structs__lint__no_subshell_let "$empty" "$__f"
  assert_failure
  assert_output --partial "| @unlet __release__ a b"
}

@test "let in subshell: accepts the statement form" {
  __f="$(fixture let_statement.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title state
  printf '%s %s' "$__read_title__title" "$__read_title__state"
  @unlet __read_title__ title state
}
FIX
)"

  @obj empty
  run __structs__lint__no_subshell_let "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let in subshell: accepts a substitution that only reads a bound variable" {
  __f="$(fixture let_reads.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title
  upper="$(printf '%s' "$__read_title__title" | tr a-z A-Z)"
  printf '%s' "$upper"
}
FIX
)"

  @obj empty
  run __structs__lint__no_subshell_let "$empty" "$__f"
  assert_success
}

@test "let in subshell: honours the allow marker" {
  __f="$(fixture let_allowed.sh <<'FIX'
probe() {
  # structs-lint: allow -- the subshell is the point: probing that @let refuses
  out="$(@let "$1" 1x a 2>&1)"
  printf '%s' "$out"
}
FIX
)"

  @obj empty
  run __structs__lint__no_subshell_let "$empty" "$__f"
  assert_success
}

@test "empty literals: one run over many files names every file's finding" {
  __one="$(fixture one.sh <<'FIX'
build() {
  acc='[]'
}
FIX
)"
  __two="$(fixture two.sh <<'FIX'
build() {
  :
  seed="{}"
}
FIX
)"

  @obj empty
  run __structs__lint__no_empty_literals "$empty" "$__one" "$__two"
  assert_failure
  assert_output --partial "one.sh:2:"
  assert_output --partial "two.sh:3:"
}

# shellcheck disable=SC2016  # the literals are the fixture's own text
@test "let pairing: flags a @let with no @unlet and spells the line to add" {
  __f="$(fixture let_leaks.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title state
  printf '%s\n' "$__read_title__title"
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_failure
  assert_output --partial 'let_leaks.sh:2:  @let "$1" __read_title__ title state -- no @unlet before the closing brace; add: @unlet __read_title__ title state'
}

# shellcheck disable=SC2016  # the literals are the fixture's own text
@test "let pairing: flags an @unlet that releases fewer keys than its @let bound" {
  __f="$(fixture let_partial.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title state
  printf '%s\n' "$__read_title__title"
  @unlet __read_title__ title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_failure
  assert_output --partial 'let_partial.sh:2:'
  assert_output --partial "the @unlet at line 4 releases title, not title state"
}

@test "let pairing: an @unlet under another prefix leaves the @let unpaired and is itself stray" {
  __f="$(fixture let_prefixes.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title
  @unlet __read_titel__ title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_failure
  assert_output --partial "let_prefixes.sh:2:"
  assert_output --partial "add: @unlet __read_title__ title"
  assert_output --partial "let_prefixes.sh:3:  @unlet __read_titel__ title -- releases what no @let in read_title bound"
}

# shellcheck disable=SC2016  # the literals are the fixture's own text
@test "let pairing: flags a prefix that is not the function's own" {
  __f="$(fixture let_prefix.sh <<'FIX'
read_title() {
  @let "$1" __hygiene__ title
  @unlet __hygiene__ title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_failure
  assert_output --partial 'let_prefix.sh:2:  @let "$1" __hygiene__ title -- the prefix of read_title begins __read_title__'
}

@test "let pairing: accepts an exact pair, whatever order the keys are released in" {
  __f="$(fixture let_paired.sh <<'FIX'
read_title() {
  @let "$1" __read_title__ title state
  printf '%s %s\n' "$__read_title__title" "$__read_title__state"
  @unlet __read_title__ state title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: a function named with a leading __ binds under <name>__" {
  __f="$(fixture let_private.sh <<'FIX'
__hygiene__read() {
  @let "$1" __hygiene__read__ title
  @unlet __hygiene__read__ title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: a plugin's inner method pairs on its own, and a @let outside any function is not read" {
  __f="$(fixture let_nested.sh <<'FIX'
@check.demo() {
  @run() {
    @let "$1" __demo_run__ a b
    @unlet __demo_run__ a b
  }
}

@let "$1" __top__ a
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: a plugin's method binds under the name the interpreter re-homes it to" {
  __f="$(fixture upload.forge.op.sh <<'FIX'
@forge.gitlab() {
  @upload_artifact() {
    @let "$1" __gitlab_upload_artifact__ name url
    @unlet __gitlab_upload_artifact__ name url
  }
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: a plugin's method is held to its re-homed prefix, not the bare method name" {
  __f="$(fixture bare.forge.op.sh <<'FIX'
@forge.gitlab() {
  @upload_artifact() {
    @let "$1" __upload_artifact__ name
    @unlet __upload_artifact__ name
  }
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_failure
  assert_output --partial "the prefix of gitlab_upload_artifact begins __gitlab_upload_artifact__"
}

@test "let pairing: one function binds two structs under suffixed prefixes" {
  __f="$(fixture compare.sh <<'FIX'
versions__compare_versions() {
  @let "$1" __versions__compare_versions__left_ major minor
  @let "$2" __versions__compare_versions__right_ major minor
  printf '%s %s
' "$__versions__compare_versions__left_major" "$__versions__compare_versions__right_major"
  @unlet __versions__compare_versions__left_ major minor
  @unlet __versions__compare_versions__right_ major minor
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: two runs under one prefix pair by the keys they name, not by their order" {
  __f="$(fixture nested_runs.sh <<'FIX'
render() {
  @let "$1" __render__ rows
  @let "$__render__rows" __render__ total
  printf '%s
' "$__render__total"
  @unlet __render__ total
  @unlet __render__ rows
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "let pairing: honours the allow marker on the @let" {
  __f="$(fixture let_allowed.sh <<'FIX'
bind_for_caller() {
  # structs-lint: allow -- the caller releases these on its own last line
  @let "$1" __bind_for_caller__ title
}
FIX
)"

  @obj empty
  run __structs__lint__let_pairs "$empty" "$__f"
  assert_success
  assert_output ""
}

# shellcheck disable=SC2016  # the literals are the fixture's own text
@test "let pairing: staged mode reports a @let added without its @unlet, and not an old one" {
  PROJ="$BATS_TEST_TMPDIR/repo"
  stage_over_baseline "$PROJ" mod.sh 'old() {
  @let "$1" __old__ a
}' 'old() {
  @let "$1" __old__ a
}

fresh() {
  @let "$1" __fresh__ a
}'

  @obj added_only '.added_only' true
  run __structs__lint__let_pairs "$added_only" "$STAGED_FILE"
  assert_failure
  assert_output --partial 'mod.sh:6:  @let "$1" __fresh__ a -- no @unlet'
  refute_output --partial 'mod.sh:2:'
}

@test "argv accumulation: flags the positionals grown by hand" {
  __f="$(fixture grown.sh <<'FIX'
publish() {
  set --
  [ -n "$ARG_REGISTRY" ] && set -- "$@" --registry "$ARG_REGISTRY"
  cargo__workspace_publish "$1" "$@"
}
FIX
)"

  @obj empty
  run __structs__lint__no_argv_accumulation "$empty" "$__f"
  assert_failure
  assert_output --partial "set -- \"\$@\" --registry \"\$ARG_REGISTRY\""
  refute_output --regexp "set --\$"
}

@test "argv accumulation: a reset or a rebind of the positionals is not the shape" {
  __f="$(fixture rebind.sh <<'FIX'
run() {
  set --
  set -- "$__run__command" "$__run__first"
  set -- "$(printf '%s' "$1")"
  "$@"
}
FIX
)"

  @obj empty
  run __structs__lint__no_argv_accumulation "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "argv accumulation: skips heredoc bodies and comments, where the idiom is documentation" {
  __f="$(fixture documented.sh <<'FIX'
: <<'DOC'
Grows the list the old way: set -- "$@" --flag
DOC
run() {
  # not: set -- "$@" --flag
  @apply "$1" "$2"
}
FIX
)"

  @obj empty
  run __structs__lint__no_argv_accumulation "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "argv accumulation: honours the allow marker" {
  __f="$(fixture allowed.sh <<'FIX'
call_with_lines() {
  # structs-lint: allow -- the split into words is the point
  set -- "$@" $__call_with_lines__lines
  "$@"
}
FIX
)"

  @obj empty
  run __structs__lint__no_argv_accumulation "$empty" "$__f"
  assert_success
  assert_output ""
}

@test "argv accumulation: the structs module is exempt" {
  mkdir -p "$BATS_TEST_TMPDIR/lib/structs"
  __f="$(fixture lib/structs/api.sh <<'FIX'
@apply() {
  set -- "$@" "$1"
}
FIX
)"

  @obj empty
  run __structs__lint__no_argv_accumulation "$empty" "$__f"
  assert_success
  assert_output ""
}
