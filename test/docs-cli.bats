#!/usr/bin/env bats
# ops docs: passes through to shell-docs' cli/docs, reached through
# SHELL_DOCS_DIR from the lock, with the arguments it was given and lib when
# none names a library, from the project's root; and prints both usages
# under --help.

setup() {
  load helpers/setup.bash
  PROJ_DIR="$BATS_RUN_TMPDIR/docs-cli/$BATS_TEST_NUMBER"
  mkdir -p "$PROJ_DIR/lib"
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" "$PROJ_DIR/lib/greet.sh"
}

docs() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/docs" "$@"
}

@test "docs: renders the project's lib/ under .ops/reference when no library is named, and passes --out and a library through" {
  run docs
  assert_success
  assert_output "wrote .ops/reference: 1 pages and README.md"
  assert_equal "$(head -1 "$PROJ_DIR/.ops/reference/lib/greet.md")" "# lib/greet.sh (module)"

  mkdir -p "$PROJ_DIR/src"
  cp "$PROJ_DIR/lib/greet.sh" "$PROJ_DIR/src/greet.sh"
  run docs --out pages src
  assert_success
  assert_output "wrote pages: 1 pages and README.md"
  assert [ -f "$PROJ_DIR/pages/src/greet.md" ]
}

@test "docs: --help prints this usage and then shell-docs'" {
  run docs --help
  assert_success
  assert_output --partial "Usage: ops docs"
  assert_output --partial "Usage: cli/docs"
}
