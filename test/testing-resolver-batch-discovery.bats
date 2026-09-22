#!/usr/bin/env bats

# Batch runner discovery (lib/testing/resolver.sh). When a runner defines
# <id>_discover_all, testing__attach_tests calls that once per discovery
# strategy, handing it every area's paths together, instead of calling
# <id>_discover separately for each area. These tests pin which function the
# resolver calls, what arguments it passes, how the results land on the
# areas, and the one-pass file query (testing__glob_files_by_area) a batch
# runner uses to gather candidates.
#
# The runners here are stub shell functions; a strategy name like "special"
# is arbitrary -- anything the resolver does not own is routed to the runner.

setup() {
  load helpers/setup.bash
  load helpers/proj.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"

  setup_proj
}

teardown() {
  if [[ -n "${TEST_PROJ:-}" ]]; then
    rm -rf "$TEST_PROJ"
  fi
  return 0
}

@test "attach_tests: calls discover_all when the runner defines it, never per-area discover" {
  # If the resolver fell back to the per-area entry point, this stub would
  # fail the whole attach -- so a passing run proves discover_all won.
  batchy_discover_all() {
    echo '{"a":["pkg/a.rs"],"b":["pkg/b.rs"]}'
  }
  batchy_discover() {
    echo "per-area discovery must not run" >&2
    return 1
  }

  local areas='{"a":{"paths":["pkg"]},"b":{"paths":["pkg"]}}'
  local suites='{"rust":{"runner":"batchy","glob":"*.rs","discovery":["special"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.a.tests.rust' <<< "$output")" '["pkg/a.rs"]'
  assert_equal "$(jq -c '.b.tests.rust' <<< "$output")" '["pkg/b.rs"]'
}

@test "attach_tests: calls discover_all exactly once, with every area's paths" {
  # The stub records each call it receives. Structured args may arrive
  # pretty-printed, so the record compacts them: one call, one line.
  spy_discover_all() {
    printf '%s|%s|%s|%s\n' \
      "$1" "$(jq -c . <<< "$2")" "$(jq -c . <<< "$3")" "$(jq -c . <<< "$4")" \
      >> "$TEST_PROJ/calls"
    echo '{}'
  }

  local areas='{"a":{"paths":["pkg"]},"b":{"paths":["lib2"]}}'
  local suites='{"rust":{"runner":"spy","glob":"*.rs","discovery":["special"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  # An empty answer attaches nothing...
  assert_equal "$(jq -c '.a.tests' <<< "$output")" '{}'
  # ...and the one call carried the strategy, both areas' paths, and the
  # suite's patterns.
  assert_equal "$(wc -l < "$TEST_PROJ/calls")" 1
  assert_equal "$(cat "$TEST_PROJ/calls")" \
    'special|{"a":["pkg"],"b":["lib2"]}|["*.rs"]|[]'
}

@test "attach_tests: calls discover_all once per discovery strategy and merges the results" {
  # The suite lists two runner-owned discovery strategies, "one" and "two".
  # Each gets its own discover_all call; the files they return for an area
  # merge into one sorted, de-duplicated list.
  multi_discover_all() {
    case "$1" in
      one) echo '{"a":["x/one.rs"]}' ;;
      two) echo '{"a":["x/two.rs","x/one.rs"]}' ;;
      *) echo '{}' ;;
    esac
  }

  local areas='{"a":{"paths":["x"]}}'
  local suites='{"rust":{"runner":"multi","glob":"*.rs","discovery":["one","two"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.a.tests.rust' <<< "$output")" '["x/one.rs","x/two.rs"]'
}

@test "attach_tests: falls back to per-area discover when the runner has no discover_all" {
  areal_discover() {
    echo '["y/f.rs"]'
  }

  local areas='{"a":{"paths":["y"]}}'
  local suites='{"rust":{"runner":"areal","glob":"*.rs","discovery":["special"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.a.tests.rust' <<< "$output")" '["y/f.rs"]'
}

@test "attach_tests: drops files a runner returns for an area that does not exist" {
  ghosty_discover_all() {
    echo '{"a":["pkg/a.rs"],"ghost":["pkg/ghost.rs"]}'
  }

  local areas='{"a":{"paths":["pkg"]}}'
  local suites='{"rust":{"runner":"ghosty","glob":"*.rs","discovery":["special"]}}'

  run testing__attach_tests "$areas" "$suites"
  assert_success
  assert_equal "$(jq -c '.a.tests.rust' <<< "$output")" '["pkg/a.rs"]'
  assert_equal "$(jq -r '.ghost // "absent"' <<< "$output")" "absent"
}

@test "glob_files_by_area: returns each area's matching files, sorted and unique" {
  make_file "lib/b.rs"
  make_file "lib/a.rs"
  make_file "pkg/c.rs"

  run testing__glob_files_by_area '{"la":["lib"],"pk":["pkg"]}' '["*.rs"]' '[]'
  assert_success
  assert_output '{"la":["lib/a.rs","lib/b.rs"],"pk":["pkg/c.rs"]}'
}

@test "glob_files_by_area: a file under two overlapping areas is returned for both" {
  make_file "src/sub/x.rs"

  run testing__glob_files_by_area '{"outer":["src"],"inner":["src/sub"]}' '["*.rs"]' '[]'
  assert_success
  assert_equal "$(jq -c '.outer' <<< "$output")" '["src/sub/x.rs"]'
  assert_equal "$(jq -c '.inner' <<< "$output")" '["src/sub/x.rs"]'
}

@test "glob_files_by_area: applies the excludes and omits areas with no matches" {
  make_file "lib/keep.rs"
  make_file "lib/generated.rs"
  make_file "docs/guide.md"

  run testing__glob_files_by_area '{"la":["lib"],"dx":["docs"]}' '["*.rs"]' '["generated.rs"]'
  assert_success
  assert_output '{"la":["lib/keep.rs"]}'
}
