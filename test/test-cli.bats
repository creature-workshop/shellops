#!/usr/bin/env bats

# Verb wiring for cli/test, the testing front door. Selection logic itself is
# covered by test/testing-dispatch.bats; these cases pin the CLI surface: verb
# dispatch, argument validation, the plan renderer, and end-to-end runs
# through the real bats runner on a throwaway project.

setup() {
  load helpers/setup.bash

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  # Somewhere throwaway, so a dispatched run's metrics record does not land in
  # the checkout the suite is running from.
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"

  # The surrounding shell may be a review pipeline (this suite runs inside
  # one): the context verbs must not read this run's own review context or
  # inherit its escape hatches.
  unset TESTING_FULL_SUITE TESTING_SHADOW_DEFER
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID
  unset FORGE_REVIEW_BASE_SHA CI_MERGE_REQUEST_DIFF_BASE_SHA
  # The site verb reads the run's ref off the pipeline; this suite may itself
  # run in a tag's pipeline, so the cases set what they test.
  unset CI_COMMIT_TAG GITHUB_REF
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
  return 0
}

# A throwaway project with a one-suite bats testing config: lib/covered.sh
# under the lib area with its test listed explicitly, and a stray file no area
# maps. The runner resolves test paths against the working directory, so the
# helper leaves the caller cd'd into the project.
make_bats_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/stray.sh"
  cat > "$TEST_PROJ/test/covered.bats" <<'BATS'
@test "passes" { true; }
BATS
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": { "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] } } } } }
JSON
  cd "$TEST_PROJ" || return 1
}

# The same project with its one test failing, so a run's exit status has
# something real to propagate.
make_failing_proj() {
  make_bats_proj
  cat > "$TEST_PROJ/test/covered.bats" <<'BATS'
@test "fails" { false; }
BATS
}

# A throwaway project shaped like a site's checkout: a forge adaptor as the
# nested area lib.forgejo with its own test, beside the lib area and its test.
make_site_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  mkdir -p "$TEST_PROJ/lib/forgejo" "$TEST_PROJ/test"
  touch "$TEST_PROJ/lib/covered.sh" "$TEST_PROJ/lib/forgejo/api.sh"
  cat > "$TEST_PROJ/test/covered.bats" <<'BATS'
@test "passes" { true; }
BATS
  cat > "$TEST_PROJ/test/forgejo.bats" <<'BATS'
@test "adaptor passes" { true; }
BATS
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": { "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats"] },
    "areas": { "forgejo": { "source": "lib/forgejo", "tests": { "unit": ["test/forgejo.bats"] } } } } } } }
JSON
  cd "$TEST_PROJ" || return 1
}

make_unconfigured_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
  echo '{}' > "$TEST_PROJ/manifest.json"
  cd "$TEST_PROJ" || return 1
}

@test "cli/test --help prints usage" {
  run "$SHELLOPS_DIR/cli/test" --help
  assert_success
  assert_output --partial "Usage: ops test"
}

@test "cli/test area without names is rejected" {
  run "$SHELLOPS_DIR/cli/test" area
  assert_failure
  assert_output --partial "at least one area name is required"
}

@test "cli/test files without paths is rejected" {
  run "$SHELLOPS_DIR/cli/test" files
  assert_failure
  assert_output --partial "at least one path is required"
}

@test "cli/test shard-of without paths is rejected" {
  run "$SHELLOPS_DIR/cli/test" shard-of
  assert_failure
  assert_output --partial "at least one path is required"
}

@test "cli/test shard-of prints every file outside a parallel job, and this shard's share inside one" {
  run env -u CI_NODE_INDEX -u CI_NODE_TOTAL "$SHELLOPS_DIR/cli/test" shard-of test/c.bats test/a.bats test/b.bats
  assert_success
  assert_output "$(printf 'test/a.bats\ntest/b.bats\ntest/c.bats')"

  run env CI_NODE_INDEX=2 CI_NODE_TOTAL=2 "$SHELLOPS_DIR/cli/test" shard-of test/c.bats test/a.bats test/b.bats
  assert_success
  assert_output "test/b.bats"
}

@test "cli/test all with an argument is rejected" {
  run "$SHELLOPS_DIR/cli/test" all lib
  assert_failure
  assert_output --partial "unexpected argument 'lib'"
}

@test "cli/test trace with an argument is rejected" {
  run "$SHELLOPS_DIR/cli/test" trace lib
  assert_failure
  assert_output --partial "unexpected argument 'lib'"
}

@test "cli/test trace --budget without a value is rejected" {
  run "$SHELLOPS_DIR/cli/test" trace --budget
  assert_failure
  assert_output --partial "Missing value for --budget"
}

@test "cli/test trace --budget that is not a duration is rejected" {
  run "$SHELLOPS_DIR/cli/test" trace --budget 2h30
  assert_failure
  assert_output --partial "takes a duration such as 2h30m"
}

@test "plan for a mapped path narrows to its area's tests and runs nothing" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" plan lib/covered.sh
  assert_success
  assert_output --partial "plan: selected"
  assert_output --partial "areas: lib"
  assert_output --partial "suite unit (1 file(s)):"
  assert_output --partial "test/covered.bats"
  [ ! -d "$TESTING_METRICS_DIR" ]
}

@test "plan prints each of a suite's selected files on its own line, indented" {
  make_bats_proj
  touch "$TEST_PROJ/test/also-covered.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": { "lib": { "source": "lib", "tests": { "unit": ["test/covered.bats", "test/also-covered.bats"] } } } } }
JSON
  run "$SHELLOPS_DIR/cli/test" plan lib/covered.sh
  assert_success
  assert_output --partial "suite unit (2 file(s)):"
  assert_output --partial "  test/also-covered.bats"
  assert_output --partial "  test/covered.bats"
}

@test "plan for a path in a full_suite area names the area and the file that reached it" {
  make_bats_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": {
  "suites": { "unit": { "runner": "bats", "root": "test", "glob": "*.bats" } },
  "areas": { "lib": { "source": "lib", "full_suite": true, "tests": { "unit": ["test/covered.bats"] } } } } }
JSON
  run "$SHELLOPS_DIR/cli/test" plan lib/covered.sh
  assert_success
  assert_output --partial "plan: full_suite (full_suite_area)"
  assert_output --partial "widened by: lib (lib/covered.sh)"
  assert_output --partial "suites (in full): unit"
}

@test "plan for a mapped and an unmapped path is mapping drift" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" plan lib/covered.sh stray.sh
  assert_success
  assert_output --partial "plan: full_suite (mapping_drift)"
  assert_output --partial "suites (in full): unit"
}

@test "plan for only an unmapped path still widens to the full suite" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" plan stray.sh
  assert_success
  assert_output --partial "plan: full_suite"
  assert_output --partial "suites (in full): unit"
}

@test "plan without paths outside a review falls back to the full suite" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" plan
  assert_success
  assert_output --partial "plan: full_suite (no_labels)"
  assert_output --partial "areas: (none)"
  assert_output --partial "suites (in full): unit"
}

@test "plan without a testing config plans every registered framework" {
  make_unconfigured_proj
  run "$SHELLOPS_DIR/cli/test" plan
  assert_success
  assert_output --partial "plan: full_suite (no_config)"
  assert_output --partial "frameworks (in full): bats cargo"
}

@test "area runs the named area's tests" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" area lib
  assert_success
  assert_output --partial "running suite 'unit' via runner 'bats'"
  [ -d "$TESTING_METRICS_DIR" ]
}

@test "area --own runs the named area's own tests and says so" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" area --own lib
  assert_success
  assert_output --partial "running the named areas' own tests, none of their importers'"
  assert_output --partial "running suite 'unit' via runner 'bats'"
}

@test "area --own without names is rejected" {
  run "$SHELLOPS_DIR/cli/test" area --own
  assert_failure
  assert_output --partial "at least one area name is required"
}

@test "files runs the tests its paths' areas select" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" files lib/covered.sh
  assert_success
  assert_output --partial "running suite 'unit' via runner 'bats'"
}

@test "all runs every suite in the config in full" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" all
  assert_success
  assert_output --partial "full suite forced"
}

@test "the bare verb outside a review runs the full suite" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test"
  assert_success
  assert_output --partial "no area/* labels"
}

@test "suite runs the named suite in full and writes no record" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" suite unit
  assert_success
  assert_output --partial "running full suite 'unit' via runner 'bats'"
  [ ! -d "$TESTING_METRICS_DIR" ]
}

@test "suite without a name is rejected" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" suite
  assert_failure
  assert_output --partial "a suite name is required"
}

@test "suite with test files runs those files through the suite's runner and writes no record" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" suite unit test/covered.bats
  assert_success
  assert_output --partial "running suite 'unit' via runner 'bats' (1 file(s))"
  [ ! -d "$TESTING_METRICS_DIR" ]
}

@test "suite names one the config does not have" {
  make_bats_proj
  run "$SHELLOPS_DIR/cli/test" suite ghost
  assert_failure
  assert_output --partial "no suite 'ghost' in the testing config (suites: unit)"
}

@test "suite without a testing config is refused" {
  make_unconfigured_proj
  run "$SHELLOPS_DIR/cli/test" suite unit
  assert_failure
  assert_output --partial "no testing config"
}

@test "a failing suite fails the run" {
  make_failing_proj
  run "$SHELLOPS_DIR/cli/test" area lib
  assert_failure
}

@test "site on a branch runs every suite in full" {
  make_site_proj
  GITHUB_REF=refs/heads/main run "$SHELLOPS_DIR/cli/test" site lib.forgejo
  assert_success
  assert_output --partial "ops test site: every suite in full"
  assert_output --partial "running full suite 'unit' via runner 'bats'"
}

@test "site on a tag runs the floor, the named area's own tests, read off GITHUB_REF" {
  make_site_proj
  GITHUB_REF=refs/tags/0.1.0 run "$SHELLOPS_DIR/cli/test" site lib.forgejo
  assert_success
  assert_output --partial "ops test site: the floor, the own tests of lib.forgejo"
  assert_output --partial "running the named areas' own tests, none of their importers'"
}

@test "site on a tag runs the floor, read off CI_COMMIT_TAG" {
  make_site_proj
  CI_COMMIT_TAG=0.1.0 run "$SHELLOPS_DIR/cli/test" site lib.forgejo
  assert_success
  assert_output --partial "ops test site: the floor, the own tests of lib.forgejo"
}

@test "site --floor runs the floor on a branch" {
  make_site_proj
  GITHUB_REF=refs/heads/main run "$SHELLOPS_DIR/cli/test" site --floor lib.forgejo
  assert_success
  assert_output --partial "ops test site: the floor, the own tests of lib.forgejo"
}

@test "site without an area is rejected" {
  make_site_proj
  run "$SHELLOPS_DIR/cli/test" site
  assert_failure
  assert_output --partial "the area the site's floor runs is required"
}
