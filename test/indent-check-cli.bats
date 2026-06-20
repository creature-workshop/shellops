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
  # The submodule prune reads the repo-root .gitmodules, so point PROJ there
  # (the bats harness defaults PROJ to the test/ directory).
  LINT_CONFIG="$(@load "$SHELLOPS_DIR/lint.json" "$SHELLOPS_DIR/lib/lint/lint.schema.json")"
  PROJ="$SHELLOPS_DIR" run discover_files
  assert_success
  assert_output --partial "/cli/indent-check"
  refute_output --partial "/test/lib/"
}
