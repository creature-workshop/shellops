#!/usr/bin/env bats
# lib/reference: a module's tree renders to its page, the module's doc then
# each public function with its doc and args, the private functions by name
# and the documented constants; the trees under the compiled lib/ list in
# byte order; and the index links every page with its reach and summary.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/reference/api.sh"
  PROJ="$BATS_TEST_TMPDIR/proj"
  mkdir -p "$PROJ/lib" "$PROJ/.ops/__compiled__/lib"
  cd "$PROJ" || exit 1
  cp "$SHELLOPS_DIR/test/fixtures/compile/greet.tree.fixture.json" .ops/__compiled__/lib/greet.tree.json
}

@test "reference__page: renders the module's doc, each public function with its doc and args, the private functions by name, and the documented constant" {
  run reference__page .ops/__compiled__/lib/greet.tree.json
  assert_success
  assert_output "$(cat "$SHELLOPS_DIR/test/fixtures/reference/greet.page.fixture.md")"
}

@test "reference__page_path and reference__trees: a tree renders to lib/<path>.md, and the trees list in byte order" {
  assert_equal "$(reference__page_path .ops/__compiled__/lib/greet.tree.json)" "lib/greet.md"

  mkdir -p .ops/__compiled__/lib/b .ops/__compiled__/lib/a
  cp .ops/__compiled__/lib/greet.tree.json .ops/__compiled__/lib/b/api.tree.json
  cp .ops/__compiled__/lib/greet.tree.json .ops/__compiled__/lib/a/api.tree.json
  run reference__trees
  assert_line --index 0 ".ops/__compiled__/lib/a/api.tree.json"
  assert_line --index 1 ".ops/__compiled__/lib/b/api.tree.json"
  assert_line --index 2 ".ops/__compiled__/lib/greet.tree.json"
}

@test "reference__index: one row per module, linking its page with its reach and its doc's first line" {
  run reference__index ".ops/__compiled__/lib/greet.tree.json"
  assert_success
  assert_line --index 0 "# Reference"
  assert_line "| [\`lib/greet.sh\`](lib/greet.md) | module | Greetings, for the tree's own test. |"
}

@test "reference__write: writes every page and the index under the directory given" {
  run reference__write out
  assert_success
  assert_output --partial "wrote out/lib/greet.md"
  assert_output --partial "wrote out/README.md"
  assert [ -f out/lib/greet.md ]
  assert [ -f out/README.md ]
}
