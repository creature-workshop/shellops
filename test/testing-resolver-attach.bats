#!/usr/bin/env bats

# Deriving every area's per-suite tests (lib/testing/resolver.sh,
# testing__attach_tests). Plain attachment, the glob/exclude/"default"
# strategy switches, and the tracked-files-only rule share this file:
# they are one derivation surface, exercised through the one entry point.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

@test "attach_tests: filename strategy matches centralized tests by source stem" {
  setup_proj
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.bats' <<< "$output")" '["test/string.api.bats"]'
}

@test "attach_tests: filename strategy matches an extensionless source file" {
  setup_proj
  make_file "shell/pr-hygiene"
  make_file "test/pr-hygiene.bats"

  local areas='{"shell":{"paths":["shell"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.shell.tests.bats' <<< "$output")" '["test/pr-hygiene.bats"]'
}

@test "attach_tests: sibling strategy finds tests under the area paths" {
  setup_proj
  make_file "pkg/parser/parser.go"
  make_file "pkg/parser/parser_test.go"

  local areas='{"parser":{"paths":["pkg/parser"]}}'
  local suites='{"go":{"runner":"gotest","root":"","glob":"*_test.go","discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.parser.tests.go' <<< "$output")" '["pkg/parser/parser_test.go"]'
}

@test "attach_tests: preserves explicit overrides and unions derived tests" {
  setup_proj
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"],"tests":{"bats":["test/manual.bats"]}}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.bats' <<< "$output")" '["test/manual.bats","test/string.api.bats"]'
}

@test "attach_tests: derives each suite independently" {
  setup_proj
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"
  make_file "pkg/parser/parser.go"
  make_file "pkg/parser/parser_test.go"

  local areas='{"lib":{"paths":["lib"]},"parser":{"paths":["pkg/parser"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]},"go":{"runner":"gotest","root":"","glob":"*_test.go","discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.bats' <<< "$output")" '["test/string.api.bats"]'
  assert_equal "$(jq -c '.parser.tests.go' <<< "$output")" '["pkg/parser/parser_test.go"]'
  assert_equal "$(jq -r '.lib.tests.go // "absent"' <<< "$output")" "absent"
}

@test "attach_tests: leaves tests empty when nothing matches" {
  setup_proj
  make_file "lib/foo.sh"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests' <<< "$output")" '{}'
}

@test "attach_tests: sibling unions matches across an array of globs" {
  setup_proj
  make_file "pkg/a_test.go"
  make_file "pkg/a_test.rs"
  make_file "pkg/a.md"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":["*_test.go","*_test.rs"],"discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/a_test.go","pkg/a_test.rs"]'
}

@test "attach_tests: exclude drops matched files by basename pattern" {
  setup_proj
  make_file "pkg/real_test.go"
  make_file "pkg/gen_test.go"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":"*_test.go","exclude":"gen_*","discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/real_test.go"]'
}

@test "attach_tests: exclude accepts an array of patterns" {
  setup_proj
  make_file "pkg/keep_test.go"
  make_file "pkg/gen_test.go"
  make_file "pkg/snap_test.go"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":"*_test.go","exclude":["gen_*","snap_*"],"discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/keep_test.go"]'
}

@test "attach_tests: \"default\" expands to the runner's own default discovery" {
  setup_proj
  # bats's default discovery is [sibling, filename]; register the real runner so
  # testing__suite_defaults can supply it.
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["default"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/string.api.bats"]'
}

@test "attach_tests: a glob's ? and character class match the way the shell's do" {
  setup_proj
  make_file "pkg/a1_test.go"
  make_file "pkg/ax_test.go"
  make_file "pkg/along_test.go"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":"?[0-9]_test.go","discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/a1_test.go"]'
}

@test "attach_tests: hidden paths are not discovered" {
  setup_proj
  make_file "lib/foo.sh"
  make_file "test/foo.bats"
  make_file "test/.cache/foo.bats"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/foo.bats"]'
}

@test "attach_tests: an untracked test file is not discovered" {
  setup_git_proj
  make_file "lib/foo.sh"
  make_file "lib/bar.sh"
  make_file "test/foo.bats"
  make_file "test/bar.bats"
  track_files lib/foo.sh lib/bar.sh test/foo.bats

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["sibling","filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/foo.bats"]'
}

@test "attach_tests: an untracked build artifact is not attached as a test" {
  setup_git_proj
  make_file "engine/src/lib.rs"
  make_file "engine/target/package/engine-0.1.0/src/lib.rs"
  track_files engine/src/lib.rs

  local areas='{"engine":{"paths":["engine"]}}'
  local suites='{"rust":{"runner":"cargo","glob":"*.rs","discovery":["sibling"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.engine.tests.rust' <<< "$output")" '["engine/src/lib.rs"]'
}

@test "attach_tests: an untracked source file claims no test" {
  setup_git_proj
  make_file "lib/foo.sh"
  make_file "test/foo.bats"
  track_files test/foo.bats

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests' <<< "$output")" '{}'
}

# Writes one load line to <path> under the project, so the file loads <target>.
make_loader() {
  make_file "$1"
  printf '. %s\n' "$2" > "$TEST_PROJ/$1"
}

@test "attach_tests: an area gains the tests of every area that loads it, however many hops away" {
  setup_proj
  make_loader "lib/parser/parse.sh" "lib/lexer/lex.sh"
  make_loader "lib/lexer/lex.sh" "lib/chars/chars.sh"
  make_file "lib/chars/chars.sh"
  make_file "test/parser.bats"
  make_file "test/lexer.bats"

  local areas='{"parser":{"paths":["lib/parser"],"tests":{"unit":["test/parser.bats"]}},"lexer":{"paths":["lib/lexer"],"tests":{"unit":["test/lexer.bats"]}},"chars":{"paths":["lib/chars"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":[]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.chars.tests.unit' <<< "$output")" '["test/lexer.bats","test/parser.bats"]'
  assert_equal "$(jq -c '.chars.importer_tests' <<< "$output")" 2
  assert_equal "$(jq -c '.lexer.tests.unit' <<< "$output")" '["test/lexer.bats","test/parser.bats"]'
  assert_equal "$(jq -c '.parser.importer_tests' <<< "$output")" 0
}

@test "attach_tests: an area that runs the full suite gains no importers' tests" {
  setup_proj
  make_loader "lib/parser/parse.sh" "lib/core/core.sh"
  make_file "lib/core/core.sh"
  make_file "test/parser.bats"

  local areas='{"parser":{"paths":["lib/parser"],"tests":{"unit":["test/parser.bats"]}},"core":{"paths":["lib/core"],"full_suite":true}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":[]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.core.tests' <<< "$output")" '{}'
  assert_equal "$(jq -c '.core.importer_tests' <<< "$output")" 0
}

@test "attach_own_tests: an area keeps its own tests and gains none of its importers'" {
  setup_proj
  make_loader "lib/parser/parse.sh" "lib/lexer/lex.sh"
  make_loader "lib/lexer/lex.sh" "lib/chars/chars.sh"
  make_file "lib/chars/chars.sh"
  make_file "test/parser.bats"
  make_file "test/lexer.bats"
  make_file "test/chars.bats"

  local areas='{"parser":{"paths":["lib/parser"],"tests":{"unit":["test/parser.bats"]}},"lexer":{"paths":["lib/lexer"],"tests":{"unit":["test/lexer.bats"]}},"chars":{"paths":["lib/chars"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing__attach_own_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.chars.tests.unit' <<< "$output")" '["test/chars.bats"]'
  assert_equal "$(jq -c '.chars.importer_tests' <<< "$output")" null
  assert_equal "$(jq -c '.lexer.tests.unit' <<< "$output")" '["test/lexer.bats"]'
}

@test "with_importers: the named areas plus every area that loads one of them, however many hops away" {
  setup_proj
  make_loader "lib/parser/parse.sh" "lib/lexer/lex.sh"
  make_loader "lib/lexer/lex.sh" "lib/chars/chars.sh"
  make_file "lib/chars/chars.sh"
  make_file "lib/other/other.sh"

  local areas='{"parser":{"paths":["lib/parser"]},"lexer":{"paths":["lib/lexer"]},"chars":{"paths":["lib/chars"]},"other":{"paths":["lib/other"]}}'

  run testing__with_importers "$areas" '["chars"]'
  assert_success
  assert_struct '["chars","lexer","parser"]'
}

@test "with_importers: an area nothing loads is returned alone" {
  setup_proj
  make_file "lib/chars/chars.sh"
  make_file "lib/other/other.sh"

  local areas='{"chars":{"paths":["lib/chars"]},"other":{"paths":["lib/other"]}}'

  run testing__with_importers "$areas" '["other"]'
  assert_success
  assert_struct '["other"]'
}
