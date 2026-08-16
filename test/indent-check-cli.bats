#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/cli/indent-check"
  CLEAN_FIXTURE="$SHELLOPS_DIR/test/fixtures/indent/clean.sh"
}

# ==========================================================================
# lint_indent -- accepts clean input
# ==========================================================================

@test "lint_indent: accepts a clean fixture (exploded \$() form + heredoc prose)" {
  run lint_indent 2 0 "$CLEAN_FIXTURE"
  assert_success
  assert_output ""
}

@test "lint_indent: accepts the exploded \$( ... ) one-arg-per-line form" {
  __fixture="$BATS_TEST_TMPDIR/exploded.sh"
  cat > "$__fixture" <<'FIX'
collect() {
  __collect__out="$(printf '%s\n' \
    "one" \
    "two" \
  )"
  printf '%s' "$__collect__out"
}
FIX

  run lint_indent 2 0 "$__fixture"
  assert_success
  assert_output ""
}

@test "lint_indent: ignores odd indentation inside a heredoc body" {
  __fixture="$BATS_TEST_TMPDIR/heredoc.sh"
  cat > "$__fixture" <<'FIX'
main() {
  cat <<EOF
   three-space prose line inside a heredoc body
     five-space prose line
EOF
}
FIX

  run lint_indent 2 0 "$__fixture"
  assert_success
  assert_output ""
}

# ==========================================================================
# lint_indent -- flags violations
# ==========================================================================

@test "lint_indent: flags a hard tab in indentation" {
  __fixture="$BATS_TEST_TMPDIR/tabbed.sh"
  printf 'main() {\n\techo hi\n}\n' > "$__fixture"

  run lint_indent 2 0 "$__fixture"
  assert_failure
  assert_output --partial "tab in indentation"
}

@test "lint_indent: flags an odd (non-multiple-of-2) leading-space run" {
  __fixture="$BATS_TEST_TMPDIR/odd.sh"
  printf 'main() {\n   echo hi\n}\n' > "$__fixture"

  run lint_indent 2 0 "$__fixture"
  assert_failure
  assert_output --partial "not a multiple of 2"
}

@test "lint_indent: flags trailing whitespace" {
  __fixture="$BATS_TEST_TMPDIR/trailing.sh"
  printf 'echo hi \n' > "$__fixture"

  run lint_indent 2 0 "$__fixture"
  assert_failure
  assert_output --partial "trailing whitespace"
}

@test "lint_indent: anchors a violation to its file and line number" {
  __fixture="$BATS_TEST_TMPDIR/anchored.sh"
  printf 'a=1\n   b=2\n' > "$__fixture"

  run lint_indent 2 0 "$__fixture"
  assert_failure
  assert_output --partial "anchored.sh:2:"
}

# ==========================================================================
# lint_indent -- width and tab arguments
# ==========================================================================

@test "lint_indent: the width argument sets the required leading-space multiple" {
  __fixture="$BATS_TEST_TMPDIR/width.sh"
  printf 'main() {\n  echo hi\n}\n' > "$__fixture"

  run lint_indent 4 0 "$__fixture"
  assert_failure
  assert_output --partial "not a multiple of 4"
}

@test "lint_indent: allow_tabs=1 permits leading tabs" {
  __fixture="$BATS_TEST_TMPDIR/tabs-ok.sh"
  printf 'main() {\n\techo hi\n}\n' > "$__fixture"

  run lint_indent 2 1 "$__fixture"
  assert_success
  assert_output ""
}

# ==========================================================================
# config -- load + read lint.json (schema-validated)
# ==========================================================================

@test "load_config: reads and validates the repo lint.json" {
  CONFIG="$SHELLOPS_DIR/lint.json"
  SCHEMA="$SHELLOPS_DIR/lib/lint/lint.schema.json"

  run load_config
  assert_success
}

@test "load_config: rejects a config that violates the schema" {
  CONFIG="$BATS_TEST_TMPDIR/bad.json"
  SCHEMA="$SHELLOPS_DIR/lib/lint/lint.schema.json"
  echo '{"indent":{"width":"two"}}' > "$CONFIG"

  run load_config
  assert_failure
}

@test "config readers: width and allow_tabs come from the loaded config" {
  LINT_CONFIG='{"indent":{"width":4,"tabs":true}}'

  run config_indent_width
  assert_success
  assert_output "4"

  run config_allow_tabs
  assert_success
  assert_output "1"
}

@test "config readers: defaults apply when keys are absent" {
  LINT_CONFIG='{}'

  run config_indent_width
  assert_output "2"

  run config_allow_tabs
  assert_output "0"
}

# ==========================================================================
# discovery
# ==========================================================================

@test "discover_files: includes first-party shell and excludes vendored submodules" {
  # The no-argument sweep reads the repo index, so point PROJ at the
  # checkout (the bats harness defaults PROJ to the test/ directory).
  LINT_CONFIG="$(@load "$SHELLOPS_DIR/lint.json" "$SHELLOPS_DIR/lib/lint/lint.schema.json")"
  PROJ="$SHELLOPS_DIR" run discover_files
  assert_success
  assert_output --partial "/cli/indent-check"
  refute_output --partial "/test/lib/"
}

@test "discover_files: skips git-ignored directories" {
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

  LINT_CONFIG='{"exclude":[]}'
  PROJ="$__repo" run discover_files
  assert_success
  assert_output --partial "/cli/ok"
  refute_output --partial "junk"
}

@test "select_named: an explicit untracked shell file is still kept" {
  __f="$BATS_RUN_TMPDIR/indent-check-cli/$BATS_TEST_NUMBER/untracked.sh"
  mkdir -p "$(dirname "$__f")"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__f"

  LINT_CONFIG='{"exclude":[]}'
  run select_named "$(@arr "$__f")"
  assert_success
  assert_output --partial "untracked.sh"
}

# ==========================================================================
# paths that a newline-separated file list cannot represent
# ==========================================================================

: <<'DOC'
Carrying the file list as a struct array is what makes these two cases work. A
newline-joined string cannot represent a path that itself contains a newline:
the join is ambiguous, both halves fail the -f test, and the file is dropped
without a word -- a lint gate reporting success on a file it never opened.
DOC

@test "select_named: keeps a path containing a space" {
  __f="$BATS_TEST_TMPDIR/has space.sh"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__f"

  LINT_CONFIG='{"exclude":[]}'
  run select_named "$(@arr "$__f")"
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "$__f"
}

@test "select_named: keeps a path containing a newline" {
  __f="$(printf '%s/has\nnewline.sh' "$BATS_TEST_TMPDIR")"
  printf '#!/usr/bin/env bash\ntrue\n' > "$__f"

  LINT_CONFIG='{"exclude":[]}'
  run select_named "$(@arr "$__f")"
  assert_success
  assert_equal "$(@len "$output")" 1
  assert_equal "$(@get "$output" '.[0]')" "$__f"
}

@test "main: lints a named path containing a newline instead of skipping it" {
  __f="$(printf '%s/bad\nname.sh' "$BATS_TEST_TMPDIR")"
  printf '#!/usr/bin/env bash\nif true; then\n   echo x\nfi\n' > "$__f"
  CONFIG="$SHELLOPS_DIR/lint.json"

  run main "$__f"
  assert_failure
  assert_output --partial "indentation is not a multiple of 2"
  refute_output --partial "No files to check."
}

# ==========================================================================
# exclusion
# ==========================================================================

@test "rel_has_prefix: matches the directory itself and paths beneath it" {
  run rel_has_prefix "test" "test"
  assert_success

  run rel_has_prefix "test/lib/helper.sh" "test"
  assert_success
}

@test "rel_has_prefix: does not match a sibling sharing a name prefix" {
  run rel_has_prefix "testing/helper.sh" "test"
  assert_failure

  run rel_has_prefix "cli/indent-check" "test"
  assert_failure
}

@test "rel_is_excluded: matches any prefix given as an argument" {
  run rel_is_excluded "engine/run.sh" test planning engine
  assert_success

  run rel_is_excluded "cli/indent-check" test planning engine
  assert_failure
}

@test "rel_is_excluded: no prefixes excludes nothing" {
  run rel_is_excluded "cli/indent-check"
  assert_failure
}

@test "rel_is_excluded: matches a prefix containing a space" {
  run rel_is_excluded "my dir/run.sh" "my dir"
  assert_success

  run rel_is_excluded "my other/run.sh" "my dir"
  assert_failure
}

@test "read_config_array: reads .exclude as a struct array" {
  LINT_CONFIG='{"exclude":["planning","my dir"]}'
  run read_config_array '.exclude'
  assert_success
  assert_equal "$(@len "$output")" 2
  assert_equal "$(@get "$output" '.[1]')" "my dir"
}
