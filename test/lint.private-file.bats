#!/usr/bin/env bats
# Covers lib/lint/private_file.awk through lint__private_file: a file only
# its own module imports is named with a leading _.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/lint/_private_file.sh"

  ROOT="$TEST_DIR/fixtures/lint/private-file"
}

@test "lint__private_file: a private file named without a leading _ is a finding" {
  run lint__private_file "$(@obj)" \
    "$ROOT/lib/testing/trace/api.sh" \
    "$ROOT/lib/testing/trace/_tracer.sh" \
    "$ROOT/lib/testing/trace/location.sh" \
    "$ROOT/lib/testing/trace/kept.sh" \
    "$ROOT/lib/other/api.sh" \
    "$ROOT/cli/consumer.sh"

  assert_failure
  assert_output --partial "location.sh:1: private file location.sh belongs to lib/testing/trace; its name begins with _"
  refute_output --partial "_tracer.sh:"
  refute_output --partial "kept.sh:"
  refute_output --partial "trace/api.sh:"
  refute_output --partial "other/api.sh:"
  refute_output --partial "consumer.sh:"
}
