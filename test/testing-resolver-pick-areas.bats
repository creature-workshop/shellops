#!/usr/bin/env bats

# Picking areas out of the area map by name
# (lib/testing/resolver.sh, testing_pick_areas).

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
