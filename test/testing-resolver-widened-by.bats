#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/resolver.sh"
}

AREAS='{"lib": {"paths": ["lib"], "full_suite": true}, "lib.alpha": {"paths": ["lib/alpha"], "full_suite": false}, "cli": {"paths": ["cli"], "full_suite": false}}'

@test "widened_by: names each picked full_suite area with the changed files whose most specific area it is" {
  run testing__widened_by \
    "$AREAS" \
    '{"lib": {"paths": ["lib"], "full_suite": true}, "lib.alpha": {"paths": ["lib/alpha"], "full_suite": false}}' \
    '["lib/alpha/one.sh", "lib/log/api.sh", "lib/bare.sh"]'
  assert_success
  assert_output '[{"area":"lib","files":["lib/bare.sh","lib/log/api.sh"]}]'
}

@test "widened_by: a picked area no changed file reaches is named with no files" {
  run testing__widened_by \
    "$AREAS" \
    '{"lib": {"paths": ["lib"], "full_suite": true}}' \
    '["cli/run"]'
  assert_success
  assert_output '[{"area":"lib","files":[]}]'
}

@test "widened_by: picked areas without the tag contribute nothing" {
  run testing__widened_by \
    "$AREAS" \
    '{"lib.alpha": {"paths": ["lib/alpha"], "full_suite": false}, "cli": {"paths": ["cli"], "full_suite": false}}' \
    '["lib/alpha/one.sh", "cli/run"]'
  assert_success
  assert_output '[]'
}

@test "widened_by: a file resolves to its most specific area even when the parent is the one tagged" {
  run testing__widened_by \
    "$AREAS" \
    '{"lib": {"paths": ["lib"], "full_suite": true}}' \
    '["lib/alpha/one.sh"]'
  assert_success
  assert_output '[{"area":"lib","files":[]}]'
}
