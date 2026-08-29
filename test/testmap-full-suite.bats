#!/usr/bin/env bats

# The testing module never trusts its own selection: a change under the
# test-selection machinery resolves to a full_suite area, so dispatch runs
# every suite rather than a path-scoped (and possibly wrong) selection. An area
# whose code the other modules source earns the tag for the same reason -- its
# blast radius is every suite that loads it, not the suites named against it.
# These assertions run against shellops's OWN testmap.json, so flipping any of
# these areas back to full_suite:false fails here.

setup() {
  load helpers/setup.bash

  import \
    "$SHELLOPS_DIR/lib/areas/api.sh" \
    "$SHELLOPS_DIR/lib/testing/resolver.sh"

  # Resolve against the real repo config, not the test/ tree.
  export PROJ="$SHELLOPS_DIR"
  AREAS="$(compute_areas "$(load_areas_config)")"
}

# Asserts a changed path resolves to the named area and that area is full_suite.
assert_full_suite_path() {
  local path="$1" expected="$2"

  assert_equal "$(testing_areas_for_paths "$AREAS" "$(@arr "$path")" | jq -r '.[0]')" "$expected"
  assert_equal "$(jq -r --arg a "$expected" '.[$a].full_suite' <<< "$AREAS")" "true"
}

@test "full_suite: a change under lib/testing runs the full suite" {
  assert_full_suite_path "lib/testing/dispatch.sh" "lib.testing"
}

@test "full_suite: a change under lib/labels runs the full suite" {
  assert_full_suite_path "lib/labels/apply.sh" "lib.labels"
}

# forge, linear, labels, and testing dispatch all import lib/fingerprint, so a
# break there surfaces in suites area selection would not pick.
@test "full_suite: a change under lib/fingerprint runs the full suite" {
  assert_full_suite_path "lib/fingerprint/api.sh" "lib.fingerprint"
}

@test "full_suite: a change under .gitlab-ci/ runs the full suite" {
  assert_full_suite_path ".gitlab-ci/jobs/testing--impacted.yml" "testing-infra.ci"
}

@test "full_suite: a change to .gitlab-ci.yml runs the full suite" {
  assert_full_suite_path ".gitlab-ci.yml" "testing-infra.pipeline"
}

@test "full_suite: a non-infra lib area stays path-scoped" {
  assert_equal "$(testing_areas_for_paths "$AREAS" "$(@arr "lib/http/api.sh")" | jq -r '.[0]')" "lib.http"
  assert_equal "$(jq -r '."lib.http".full_suite' <<< "$AREAS")" "false"
}
