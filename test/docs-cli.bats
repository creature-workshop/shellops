#!/usr/bin/env bats
# ops docs: renders the reference under docs/reference, or --out, from the
# trees ops compile wrote, emptying the directory first; and refuses to run
# before any tree exists.

setup() {
  load helpers/setup.bash
  PROJ_DIR="$BATS_RUN_TMPDIR/docs-cli/$BATS_TEST_NUMBER"
  mkdir -p "$PROJ_DIR"
  git -C "$PROJ_DIR" init --quiet
}

docs() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/docs" "$@"
}

compile() {
  cd "$PROJ_DIR" && PROJ="$PROJ_DIR" "$SHELLOPS_DIR/cli/compile" "$@"
}

@test "docs: refuses to run before ops compile has written a tree" {
  run docs
  assert_failure
  assert_output --partial "run ops compile first"
}

@test "docs: writes a page per module and the index, under docs/reference or --out, emptying it first" {
  mkdir -p "$PROJ_DIR/lib"
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.sh" "$PROJ_DIR/lib/greet.sh"
  git -C "$PROJ_DIR" add lib/greet.sh
  compile >/dev/null

  run docs
  assert_success
  assert_output --partial "wrote docs/reference/lib/greet.md"
  assert_output --partial "wrote docs/reference/README.md"
  assert_equal "$(head -1 "$PROJ_DIR/docs/reference/lib/greet.md")" "# lib/greet.sh (module)"

  mkdir -p "$PROJ_DIR/pages"
  touch "$PROJ_DIR/pages/stale.md"
  run docs --out pages
  assert_success
  assert [ -f "$PROJ_DIR/pages/lib/greet.md" ]
  assert [ ! -e "$PROJ_DIR/pages/stale.md" ]
}

@test "docs: --help prints the usage" {
  run docs --help
  assert_success
  assert_output --partial "Usage: ops docs"
}
