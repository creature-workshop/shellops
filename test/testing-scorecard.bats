#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/scorecard.sh"

  testing_adapter_registered aaa || testing_register_adapter aaa
}

teardown() {
  rm -rf "${TEST_PROJ:-}"
  return 0
}

# Stub runner: enough contract for registration, plus the suite-config fragment
# the scorecard's suites validation composes. Empty defaults so the fixtures'
# explicit root/glob/discovery pass through unchanged.
aaa_run_selected() { :; }
aaa_run_all() { :; }
aaa_suite_defaults() { echo '{}'; }
aaa_suite_schema() {
  printf '%s' '{
    "type": "object",
    "required": ["runner"],
    "properties": {
      "runner": { "const": "aaa" },
      "root": { "type": "string" },
      "glob": { "type": "string" },
      "discovery": { "type": "array", "items": { "type": "string" } }
    },
    "additionalProperties": false
  }'
}

setup_proj() {
  TEST_PROJ="$(mktemp -d)"
  export PROJ="$TEST_PROJ"
}

make_file() {
  mkdir -p "$TEST_PROJ/$(dirname "$1")"
  touch "$TEST_PROJ/$1"
}

# A fixture whose mapping is total: src/alpha is a scanned+overridden area with
# one explicit test, meta covers the test tree, docs covers the loose files.
write_ready_fixture() {
  setup_proj
  make_file src/alpha/a.sh
  make_file t/alpha.t
  make_file README.md
  cat > "$TEST_PROJ/manifest.json" <<'EOF'
{
  "areas": {
    "source": "src",
    "depth": 1,
    "suites": {
      "unit": { "runner": "aaa", "root": "t", "glob": "*.t", "discovery": ["colocate"] }
    },
    "overrides": {
      "alpha": { "paths": ["src/alpha"], "tests": { "unit": ["t/alpha.t"] } },
      "meta": { "paths": ["t"], "tests": {} },
      "docs": { "paths": ["manifest.json", "README.md"], "tests": {} }
    }
  }
}
EOF
}

# Like the ready fixture but nothing covers t/ or the loose files, and an
# orphan test sits under the suite root.
write_gappy_fixture() {
  setup_proj
  make_file src/alpha/a.sh
  make_file t/alpha.t
  make_file t/orphan.t
  cat > "$TEST_PROJ/manifest.json" <<'EOF'
{
  "areas": {
    "source": "src",
    "depth": 1,
    "suites": {
      "unit": { "runner": "aaa", "root": "t", "glob": "*.t", "discovery": ["colocate"] }
    },
    "overrides": {
      "alpha": { "paths": ["src/alpha"], "tests": { "unit": ["t/alpha.t"] } }
    }
  }
}
EOF
}

@test "no areas config yields configured=false" {
  setup_proj
  echo '{"org": "kernelle-soft"}' > "$TEST_PROJ/manifest.json"

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.configured' <<<"$output")" = "false" ]
}

@test "a total mapping is ready" {
  write_ready_fixture

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.summary.ready' <<<"$output")" = "true" ]
  [ "$(jq -r '.gaps.unmapped.files | length' <<<"$output")" -eq 0 ]
  [ "$(jq -r '.summary.orphan_tests' <<<"$output")" -eq 0 ]
}

@test "per-area rows carry counts and flags" {
  write_ready_fixture

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.areas[] | select(.name == "alpha") | .total' <<<"$output")" -eq 1 ]
  [ "$(jq -r '.areas[] | select(.name == "alpha") | .tests.unit' <<<"$output")" -eq 1 ]
  [ "$(jq -r '.areas[] | select(.name == "docs") | .inert' <<<"$output")" = "true" ]
}

@test "unmapped files are reported with a top-level rollup" {
  write_gappy_fixture

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.gaps.unmapped.files | index("manifest.json")' <<<"$output")" != "null" ]
  [ "$(jq -r '.gaps.unmapped.top_level.t' <<<"$output")" -eq 2 ]
  [ "$(jq -r '.summary.ready' <<<"$output")" = "false" ]
}

@test "missing area paths are flagged" {
  write_ready_fixture
  jq '.areas.overrides.gamma = {"paths": ["src/gamma"], "tests": {}}' \
    "$TEST_PROJ/manifest.json" > "$TEST_PROJ/manifest.json.new"
  mv "$TEST_PROJ/manifest.json.new" "$TEST_PROJ/manifest.json"

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.gaps.missing_paths | length' <<<"$output")" -eq 1 ]
  [ "$(jq -r '.gaps.missing_paths[0].area' <<<"$output")" = "gamma" ]
  [ "$(jq -r '.gaps.missing_paths[0].path' <<<"$output")" = "src/gamma" ]
}

@test "dead explicit test entries are flagged" {
  write_ready_fixture
  jq '.areas.overrides.alpha.tests.unit += ["t/zzz.t"]' \
    "$TEST_PROJ/manifest.json" > "$TEST_PROJ/manifest.json.new"
  mv "$TEST_PROJ/manifest.json.new" "$TEST_PROJ/manifest.json"

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.gaps.dead_tests | length' <<<"$output")" -eq 1 ]
  [ "$(jq -r '.gaps.dead_tests[0].entry' <<<"$output")" = "t/zzz.t" ]
  [ "$(jq -r '.gaps.dead_tests[0].suite' <<<"$output")" = "unit" ]
}

@test "glob explicit test entries that match are not dead" {
  write_ready_fixture
  jq '.areas.overrides.alpha.tests.unit = ["t/*.t"]' \
    "$TEST_PROJ/manifest.json" > "$TEST_PROJ/manifest.json.new"
  mv "$TEST_PROJ/manifest.json.new" "$TEST_PROJ/manifest.json"

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.gaps.dead_tests | length' <<<"$output")" -eq 0 ]
}

@test "orphan tests are caught per suite" {
  write_gappy_fixture

  run testing_scorecard
  [ "$status" -eq 0 ]
  [ "$(jq -r '.gaps.orphans.unit | length' <<<"$output")" -eq 1 ]
  [ "$(jq -r '.gaps.orphans.unit[0]' <<<"$output")" = "t/orphan.t" ]
  [ "$(jq -r '.summary.orphan_tests' <<<"$output")" -eq 1 ]
}

@test "invalid suites config fails" {
  write_ready_fixture
  jq '.areas.suites.unit.bogus = true' \
    "$TEST_PROJ/manifest.json" > "$TEST_PROJ/manifest.json.new"
  mv "$TEST_PROJ/manifest.json.new" "$TEST_PROJ/manifest.json"

  run testing_scorecard
  [ "$status" -ne 0 ]
}

@test "render reports gaps and the verdict" {
  write_gappy_fixture
  scorecard="$(testing_scorecard)"

  run testing_scorecard_render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"unmapped files"* ]]
  [[ "$output" == *"orphan tests (unit"* ]]
  [[ "$output" == *"ready: no"* ]]
}

@test "render reports ready on a total mapping" {
  write_ready_fixture
  scorecard="$(testing_scorecard)"

  run testing_scorecard_render "$scorecard"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ready: yes"* ]]
}

@test "cli/test scorecard --json emits the report" {
  setup_proj
  make_file src/alpha/a.sh
  cat > "$TEST_PROJ/manifest.json" <<'EOF'
{
  "areas": {
    "source": "src",
    "depth": 1,
    "overrides": {
      "alpha": { "paths": ["src/alpha"], "tests": {} },
      "meta": { "paths": ["manifest.json"], "tests": {} }
    }
  }
}
EOF

  run "$SHELLOPS_DIR/cli/test" scorecard --json
  [ "$status" -eq 0 ]
  [ "$(jq -r '.configured' <<<"$output")" = "true" ]
}

@test "cli/test rejects an unknown verb" {
  run "$SHELLOPS_DIR/cli/test" frobnicate
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown verb"* ]]
}
