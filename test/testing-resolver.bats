#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  local path="$1"
  mkdir -p "$TEST_PROJ/$(dirname "$path")"
  touch "$TEST_PROJ/$path"
}

# A $PROJ that is a git work tree, for the cases that turn on what the index
# holds rather than on what the tree holds.
setup_git_proj() {
  setup_proj
  git -C "$TEST_PROJ" init --quiet
}

# Puts the named files in the index -- the only way a file becomes discoverable
# in a git work tree.
track_files() {
  git -C "$TEST_PROJ" add -- "$@"
}

# ==========================================================================
# testing_areas_for_paths
# ==========================================================================

@test "areas_for_paths: single area matched by directory prefix" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed='["lib/foo.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib"]'
}

@test "areas_for_paths: matches when an area path equals the file exactly" {
  local areas='{"makefile":{"paths":["Makefile"]}}'
  local changed='["Makefile"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["makefile"]'
}

@test "areas_for_paths: most specific nested area wins over a catch-all" {
  local areas='{"all":{"paths":["lib"]},"structs":{"paths":["lib/structs"]}}'
  local changed='["lib/structs/api.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["structs"]'
}

@test "areas_for_paths: a nested area wins by its dotted name over its parent" {
  local areas='{"engine":{"paths":["engine"]},"engine.parser":{"paths":["engine/parser"]}}'
  local changed='["engine/parser/lex.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["engine.parser"]'
}

@test "areas_for_paths: unions and sorts area names across files" {
  local areas='{"lib":{"paths":["lib"]},"cli":{"paths":["cli"]}}'
  local changed='["cli/run.sh","lib/foo.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["cli","lib"]'
}

@test "areas_for_paths: ignores files that match no area" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed='["docs/readme.md","lib/foo.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib"]'
}

@test "areas_for_paths: matches any of an area's multiple paths" {
  local areas='{"dispatch":{"paths":["shell/ops","shell/action"]}}'
  local changed='["shell/action/run.sh"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["dispatch"]'
}

@test "areas_for_paths: a changed test file maps to the area whose tests list it" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/dispatch.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib.testing"]'
}

@test "areas_for_paths: a test listed by several areas maps to all of them" {
  local areas='{"a":{"paths":["lib/a"],"tests":{"unit":["test/shared.bats"]}},"b":{"paths":["lib/b"],"tests":{"unit":["test/shared.bats"]}}}'
  local changed='["test/shared.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["a","b"]'
}

@test "areas_for_paths: a test no area lists contributes nothing" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/orphan.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '[]'
}

@test "areas_for_paths: a test maps to its precise sub-area, not the full_suite parent" {
  local areas='{"lib":{"paths":["lib"],"full_suite":true,"tests":{}},"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'
  local changed='["test/dispatch.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["lib.testing"]'
}

@test "areas_for_paths: a test a full_suite area lists maps to that area" {
  local areas='{"big":{"paths":["lib/big"],"full_suite":true,"tests":{"unit":["test/big.bats"]}}}'
  local changed='["test/big.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["big"]'
}

@test "areas_for_paths: a test shared by a full_suite and a precise area maps to both" {
  local areas='{"big":{"paths":["lib/big"],"full_suite":true,"tests":{"unit":["test/shared.bats"]}},"small":{"paths":["lib/small"],"tests":{"unit":["test/shared.bats"]}}}'
  local changed='["test/shared.bats"]'

  run testing_areas_for_paths "$areas" "$changed"
  assert_success
  assert_output '["big","small"]'
}

# ==========================================================================
# testing_unmapped_for_paths
# ==========================================================================

@test "unmapped_for_paths: a source file under an area path is mapped" {
  local areas='{"lib":{"paths":["lib"]}}'

  run testing_unmapped_for_paths "$areas" '["lib/foo.sh"]'
  assert_success
  assert_output '[]'
}

@test "unmapped_for_paths: a test file an area lists is mapped" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'

  run testing_unmapped_for_paths "$areas" '["test/dispatch.bats"]'
  assert_success
  assert_output '[]'
}

@test "unmapped_for_paths: a file matching no path and no test is unmapped" {
  local areas='{"lib.testing":{"paths":["lib/testing"],"tests":{"unit":["test/dispatch.bats"]}}}'

  run testing_unmapped_for_paths "$areas" '["test/orphan.bats","docs/x.md"]'
  assert_success
  assert_output '["test/orphan.bats","docs/x.md"]'
}

# ==========================================================================
# testing_tests_for_areas
# ==========================================================================

@test "tests_for_areas: unions test files per suite across areas" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"]}},"b":{"tests":{"bats":["test/b.bats"]}}}'
  local names='["a","b"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(jq -c '.bats' <<< "$output")" '["test/a.bats","test/b.bats"]'
}

@test "tests_for_areas: selects by dotted area name" {
  local areas='{"engine":{"tests":{"bats":["test/engine.bats"]}},"engine.parser":{"tests":{"bats":["test/parser.bats"]}}}'
  local names='["engine.parser"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_output '{"bats":["test/parser.bats"]}'
}

@test "tests_for_areas: groups files by suite" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"],"go":["pkg/a_test.go"]}}}'
  local names='["a"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(jq -r '.bats[0]' <<< "$output")" "test/a.bats"
  assert_equal "$(jq -r '.go[0]' <<< "$output")" "pkg/a_test.go"
}

@test "tests_for_areas: dedupes files shared within a suite" {
  local areas='{"a":{"tests":{"bats":["test/shared.bats"]}},"b":{"tests":{"bats":["test/shared.bats"]}}}'
  local names='["a","b"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_equal "$(jq -c '.bats' <<< "$output")" '["test/shared.bats"]'
}

@test "tests_for_areas: areas without tests contribute nothing" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"]}},"b":{"paths":["b"]}}'
  local names='["a","b"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_output '{"bats":["test/a.bats"]}'
}

@test "tests_for_areas: omits suites whose union is empty" {
  local areas='{"a":{"tests":{"bats":["test/a.bats"],"go":[]}}}'
  local names='["a"]'

  run testing_tests_for_areas "$areas" "$names"
  assert_success
  assert_output '{"bats":["test/a.bats"]}'
}

# ==========================================================================
# testing_pick_areas
# ==========================================================================

@test "pick_areas: keeps only the named areas and drops the rest" {
  local areas='{"a":{"paths":["a"]},"b.c":{"paths":["b/c"]},"d":{"paths":["d"]}}'
  local names='["a","b.c"]'

  run testing_pick_areas "$areas" "$names"
  assert_success
  assert_equal "$(jq -cS 'keys' <<< "$output")" '["a","b.c"]'
}

@test "pick_areas: a requested name absent from the map is omitted" {
  local areas='{"a":{"paths":["a"]}}'
  local names='["a","ghost"]'

  run testing_pick_areas "$areas" "$names"
  assert_success
  assert_equal "$(jq -cS 'keys' <<< "$output")" '["a"]'
}

@test "pick_areas: no names yields an empty map" {
  local areas='{"a":{"paths":["a"]},"b":{"paths":["b"]}}'
  local names='[]'

  run testing_pick_areas "$areas" "$names"
  assert_success
  assert_output '{}'
}

# ==========================================================================
# testing_attach_tests
# ==========================================================================

@test "attach_tests: filename strategy matches centralized tests by source stem" {
  setup_proj
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.bats' <<< "$output")" '["test/string.api.bats"]'
}

@test "attach_tests: filename strategy matches an extensionless source file" {
  setup_proj
  make_file "shell/pr-hygiene"
  make_file "test/pr-hygiene.bats"

  local areas='{"shell":{"paths":["shell"]}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.shell.tests.bats' <<< "$output")" '["test/pr-hygiene.bats"]'
}

@test "attach_tests: sibling strategy finds tests under the area paths" {
  setup_proj
  make_file "pkg/parser/parser.go"
  make_file "pkg/parser/parser_test.go"

  local areas='{"parser":{"paths":["pkg/parser"]}}'
  local suites='{"go":{"runner":"gotest","root":"","glob":"*_test.go","discovery":["sibling"]}}'

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.parser.tests.go' <<< "$output")" '["pkg/parser/parser_test.go"]'
}

@test "attach_tests: preserves explicit overrides and unions derived tests" {
  setup_proj
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"],"tests":{"bats":["test/manual.bats"]}}}'
  local suites='{"bats":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests' <<< "$output")" '{}'
}

# ==========================================================================
# multi-glob, exclude, and the "default" strategy
# ==========================================================================

@test "attach_tests: sibling unions matches across an array of globs" {
  setup_proj
  make_file "pkg/a_test.go"
  make_file "pkg/a_test.rs"
  make_file "pkg/a.md"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":["*_test.go","*_test.rs"],"discovery":["sibling"]}}'

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/a_test.go","pkg/a_test.rs"]'
}

@test "attach_tests: exclude drops matched files by basename pattern" {
  setup_proj
  make_file "pkg/real_test.go"
  make_file "pkg/gen_test.go"

  local areas='{"pkg":{"paths":["pkg"]}}'
  local suites='{"t":{"runner":"gotest","glob":"*_test.go","exclude":"gen_*","discovery":["sibling"]}}'

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.pkg.tests.t' <<< "$output")" '["pkg/keep_test.go"]'
}

@test "attach_tests: \"default\" expands to the runner's own default discovery" {
  setup_proj
  # bats's default discovery is [sibling, filename]; register the real runner so
  # testing_suite_defaults can supply it.
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"
  make_file "lib/string.api.sh"
  make_file "test/string.api.bats"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["default"]}}'

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/foo.bats"]'
}

# ==========================================================================
# discovery is driven by the git index
# ==========================================================================

@test "attach_tests: an untracked test file is not discovered" {
  setup_git_proj
  make_file "lib/foo.sh"
  make_file "lib/bar.sh"
  make_file "test/foo.bats"
  make_file "test/bar.bats"
  track_files lib/foo.sh lib/bar.sh test/foo.bats

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["sibling","filename"]}}'

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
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

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests' <<< "$output")" '{}'
}

# ==========================================================================
# oversized payloads -- a jq argument past the kernel's per-argument limit
# takes the exec down with it, so no list that grows with the repo may ride
# there, and one that does must say so
# ==========================================================================

# A string of $1 'a's, built by jq so the size costs one process rather than an
# argument list of its own.
argv_filler() {
  jq -rn --argjson n "$1" '"a" * $n'
}

# MAX_ARG_STRLEN is a Linux constant. Other kernels bound only the total size of
# argv, so the per-argument boundary these two pin does not exist to be found.
require_per_argument_limit() {
  [ "$(uname -s)" = "Linux" ] || skip "no per-argument argv limit on this kernel"
}

@test "argv limit: MAX_ARGV_BYTES is the kernel's own PAGE_SIZE * 32, less the NUL" {
  run __testing_resolver__max_argv_bytes
  assert_success
  assert_output "$(( $(getconf PAGE_SIZE) * 32 - 1 ))"
}

@test "argv limit: a getconf that answers with nothing usable falls back to the 4 KiB page" {
  getconf() { return 1; }
  export -f getconf

  run __testing_resolver__max_argv_bytes
  assert_success
  assert_output "131071"
}

@test "argv limit: a value of exactly MAX_ARGV_BYTES execs" {
  require_per_argument_limit

  run jq -n --arg v "$(argv_filler "$__testing_resolver__MAX_ARGV_BYTES")" '$v | length'
  assert_success
  assert_output "$__testing_resolver__MAX_ARGV_BYTES"
}

@test "argv limit: one byte over MAX_ARGV_BYTES does not exec at all" {
  require_per_argument_limit

  run jq -n --arg v "$(argv_filler $((__testing_resolver__MAX_ARGV_BYTES + 1)))" '$v | length'
  assert_failure
}

@test "attach_tests: an area with more source files than fit in a jq argument still derives" {
  setup_proj
  make_file "test/wide.bats"
  # Comfortably past MAX_ARG_STRLEN (128 KiB) once rendered as a JSON array.
  mkdir -p "$TEST_PROJ/lib/wide"
  ( cd "$TEST_PROJ/lib/wide" && seq 1 4000 | sed 's|^|padding-for-the-argument-limit-|;s|$|.sh|' | xargs touch )
  touch "$TEST_PROJ/lib/wide/wide.sh"

  local areas='{"lib":{"paths":["lib"]}}'
  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.lib.tests.unit' <<< "$output")" '["test/wide.bats"]'
}

@test "areas_for_paths: a changed-file list too large for a jq argument fails loudly" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed
  # Sized off the limit rather than a fixed count, so this still overshoots on a
  # kernel whose pages (and so whose MAX_ARG_STRLEN) are larger than 4 KiB.
  changed="$(jq -cn --argjson n $((__testing_resolver__MAX_ARGV_BYTES / 40)) \
    '[range($n) | "lib/padding/for/the/argument/limit/file-\(.).sh"]')"

  run testing_areas_for_paths "$areas" "$changed"
  assert_failure
  assert_output --partial "over the"
}

@test "areas_for_paths: a non-ASCII list is measured in bytes, not characters" {
  local areas='{"lib":{"paths":["lib"]}}'
  local changed
  # Three-byte characters, so at roughly 59 characters and 149 bytes an entry
  # this lands under the limit counted as characters and over it counted the way
  # the kernel counts, on any page size.
  changed="$(jq -cn --argjson n $((__testing_resolver__MAX_ARGV_BYTES / 100)) \
    '[range($n) | "lib/" + ("\u2026" * 45) + "/file-\(.).sh"]')"

  run testing_areas_for_paths "$areas" "$changed"
  assert_failure
  assert_output --partial "over the"
}

# ==========================================================================
# testing_derive_for_files -- ad-hoc "what tests does a runner claim for these
# files?" query (the added-unmapped net-new path)
# ==========================================================================

@test "derive_for_files: a net-new source file claims its filename-matched test" {
  setup_proj
  make_file "lib/newmod/foo.sh"
  make_file "test/foo.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_derive_for_files '["lib/newmod/foo.sh"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/foo.bats"]'
}

@test "derive_for_files: a net-new test file claims itself (sibling)" {
  setup_proj
  make_file "test/feature.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["sibling"]}}'

  run testing_derive_for_files '["test/feature.bats"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/feature.bats"]'
}

@test "derive_for_files: a file no strategy matches yields no suite (the floor signal)" {
  setup_proj
  make_file "docs/guide.md"
  make_file "test/foo.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_derive_for_files '["docs/guide.md"]' "$suites"
  assert_success
  assert_output '{}'
}

@test "derive_for_files: unions the derived tests across several files" {
  setup_proj
  make_file "lib/a/one.sh"
  make_file "lib/b/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"

  local suites='{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["filename"]}}'

  run testing_derive_for_files '["lib/a/one.sh","lib/b/two.sh"]' "$suites"
  assert_success
  assert_equal "$(jq -c '.unit' <<< "$output")" '["test/one.bats","test/two.bats"]'
}
