#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/dispatch.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
  # Somewhere throwaway, so a dispatched run's metrics record does not land in
  # the checkout the suite is running from.
  export TESTING_METRICS_DIR="$TEST_TMP/metrics"
  export AAA_LOG="$TEST_TMP/aaa.log"
  export BBB_LOG="$TEST_TMP/bbb.log"
  export AAA_RC=0
  export BBB_RC=0

  # The escape-hatch env must not leak in from the surrounding shell, or every
  # selection test would force the full suite.
  unset TESTING_FULL_SUITE

  # Stub adapters register fresh in every test's subshell (adapter.sh is
  # re-source-safe, so the registry starts empty here).
  @is_true "$(testing__adapter_registered aaa)" || testing__register_adapter aaa
  @is_true "$(testing__adapter_registered bbb)" || testing__register_adapter bbb
  @is_true "$(testing__adapter_registered ddd)" || testing__register_adapter ddd
}

teardown() {
  rm -rf "${TEST_TMP:-}" "${TEST_PROJ:-}"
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

set_review_context() {
  export FORGE_REVIEW_IID="$1"
  export FORGE_API_URL="https://forge.example.com/api/v4"
  export FORGE_PROJECT_ID="3"
  export FORGE_TOKEN="secret-token"
}

set_review_context_without_token() {
  export FORGE_REVIEW_IID="$1"
  export FORGE_API_URL="https://forge.example.com/api/v4"
  export FORGE_PROJECT_ID="3"
  unset FORGE_TOKEN GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN
}

# Stub adapters that record the files they were handed and return a controllable
# exit code, so routing and exit-code aggregation are testable without a real run.
# Their fragments allow the bats-style root/glob/discovery overrides so the
# run_impacted fixtures (which set those fields explicitly) validate; their
# defaults are empty so an explicit manifest config passes through unchanged.
aaa_run_selected() { shift; printf '%s\n' "$*" >> "$AAA_LOG"; return "${AAA_RC:-0}"; }
aaa_run_all() { printf 'RUN_ALL\n' >> "$AAA_LOG"; }
aaa_suite_schema() { __stub_suite_schema aaa; }
aaa_suite_defaults() { echo '{}'; }
aaa_strategies() { echo '["filename"]'; }   # opts into the resolver-owned filename strategy

bbb_run_selected() { shift; printf '%s\n' "$*" >> "$BBB_LOG"; return "${BBB_RC:-0}"; }
bbb_run_all() { printf 'RUN_ALL\n' >> "$BBB_LOG"; }
bbb_suite_schema() { __stub_suite_schema bbb; }
bbb_suite_defaults() { echo '{}'; }

# A runner that owns its layout DEFAULTS, so a runner-only manifest suite still
# resolves: a bare { "runner": "ddd" } picks up these root/glob/discovery values.
ddd_run_selected() { shift; printf '%s\n' "$*" >> "$AAA_LOG"; return "${AAA_RC:-0}"; }
ddd_run_all() { :; }
ddd_suite_schema() { __stub_suite_schema ddd; }
ddd_suite_defaults() { echo '{"runner":"ddd","root":"test","glob":"*.bats","discovery":["filename"]}'; }
ddd_strategies() { echo '["filename"]'; }   # opts into the resolver-owned filename strategy

# A runner that always fails, so a failed run is expressible without a test body
# reaching for the shared exit-code env the other stubs read. It registers only
# in the test that wants it, so the run-everything tests stay green.
fff_run_selected() { shift; printf '%s\n' "$*" >> "$AAA_LOG"; return 1; }
fff_run_all() { printf 'RUN_ALL\n' >> "$AAA_LOG"; return 1; }
fff_suite_schema() { __stub_suite_schema fff; }
fff_suite_defaults() { echo '{}'; }
fff_strategies() { echo '["filename"]'; }

# A permissive-but-discriminated fragment for a stub runner: pins runner via
# const, allows root/glob/discovery overrides, rejects everything else.
__stub_suite_schema() {
  printf '%s' '{
    "type": "object",
    "required": ["runner"],
    "properties": {
      "runner": { "const": "'"$1"'" },
      "root": { "type": "string" },
      "glob": { "type": "string" },
      "discovery": { "type": "array", "items": { "type": "string" } }
    },
    "additionalProperties": false
  }'
}

@test "areas_from_labels: keeps area/* labels, strips prefix, sorts, dedupes" {
  run testing__areas_from_labels '["area/lib","type/feature","area/cli","area/lib"]'
  assert_success
  assert_struct '["cli","lib"]'
}

@test "areas_from_labels: no area labels yields an empty array" {
  run testing__areas_from_labels '["type/feature","quality/test"]'
  assert_success
  assert_struct '[]'
}

@test "dispatch_selected: routes each suite to its declared runner with its files" {
  local selected='{"unit":["test/a.bats","test/b.bats"],"crate":["engine/x.rs"]}'
  local suites='{"unit":{"runner":"aaa"},"crate":{"runner":"bbb"}}'

  run testing__dispatch_selected "$selected" "$suites"
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/a.bats test/b.bats"
  assert_equal "$(cat "$BBB_LOG")" "engine/x.rs"
}

@test "dispatch_selected: runner defaults to the suite name when unconfigured" {
  local selected='{"aaa":["test/a.bats"]}'

  run testing__dispatch_selected "$selected" '{}'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/a.bats"
}

@test "dispatch_selected: a failing suite fails the overall result but others still run" {
  export AAA_RC=1
  local selected='{"unit":["test/a.bats"],"crate":["engine/x.rs"]}'
  local suites='{"unit":{"runner":"aaa"},"crate":{"runner":"bbb"}}'

  run testing__dispatch_selected "$selected" "$suites"
  assert_failure
  assert_equal "$(cat "$BBB_LOG")" "engine/x.rs"
}

@test "dispatch_selected: an empty selection is a no-op" {
  run testing__dispatch_selected '{}' '{}'
  assert_success
  [ ! -f "$AAA_LOG" ]
}

@test "dispatch_selected: a suite with no files is skipped" {
  local selected='{"unit":[]}'

  run testing__dispatch_selected "$selected" '{"unit":{"runner":"aaa"}}'
  assert_success
  [ ! -f "$AAA_LOG" ]
}

@test "dispatch_selected: an unregistered adapter fails with a clear error" {
  local selected='{"weird":["test/a.bats"]}'

  run testing__dispatch_selected "$selected" '{"weird":{"runner":"ghost"}}'
  assert_failure
  assert_output --partial "not registered"
}

@test "area_names_from_review: no review in context yields an empty array" {
  unset FORGE_REVIEW_IID CI_MERGE_REQUEST_IID

  run --separate-stderr testing__area_names_from_review
  assert_success
  assert_stderr --partial "no code review in context"
  assert_struct '[]'
}

@test "area_names_from_review: reads the review's area/* labels via the fetch seam" {
  set_review_context "42"
  __testing__dispatch__fetch_labels() { echo '["area/lib","type/feature","area/cli"]'; }

  run --separate-stderr testing__area_names_from_review
  assert_success
  assert_struct '["cli","lib"]'
}

@test "area_names_from_review: errors when a token is missing but a review is in context" {
  set_review_context_without_token "42"

  run testing__area_names_from_review
  assert_failure
  assert_output --partial "cannot read review labels"
}

@test "run_impacted: resolves areas to per-suite tests and dispatches them" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
}

@test "run_impacted: a runner-only suite resolves using the runner's defaults" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "ddd" } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
}

@test "run_impacted: an override is honored over the runner default" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "spec/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "ddd", "root": "spec" } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "spec/one.bats"
}

@test "run_impacted: a suite naming an unknown runner is rejected" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "ghost" } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_failure
  assert_output --partial "invalid testing.suites config"
}

@test "run_impacted: no testing config runs every registered framework in full" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_output --partial "no testing config"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: an area with no matching tests and no inert declaration widens to the full suite" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_output --partial "untested area(s) alpha"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
}

# OPS-255: an inert area (explicit empty tests) is selected and resolves to zero
# tests, so a change to it runs nothing -- distinct from the unmapped case, which
# would fall back to the full suite. This is the contract the testmap's repo.*
# inert areas (docs, dotfiles, repo config) rely on.
@test "run_impacted: an inert area with empty tests runs nothing, not the full suite" {
  setup_proj
  make_file "docs/guide.md"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "docs": { "source": "docs", "tests": {} } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["docs"]'
  assert_success
  assert_output --partial "no impacted tests"
  [ ! -f "$AAA_LOG" ]
}

@test "run_impacted: a nested area resolves by its dotted name" {
  setup_proj
  make_file "lib/alpha/beta/two.sh"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha",
    "areas": { "beta": { "source": "lib/alpha/beta" } } } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted "$(testing__areas_from_labels '["area/alpha.beta"]')"
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/two.bats"
}

@test "run_impacted: an impacted full_suite area runs every suite in full" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "lib": { "source": "lib", "full_suite": true } },
  "suites": {
    "one": { "runner": "aaa" },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '["lib"]'
  assert_success
  assert_output --partial "tagged full_suite"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: a run widened by a full_suite area names the area and the files that reached it, in the log and on the record" {
  setup_proj
  make_file "lib/log/api.sh"
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "lib": { "source": "lib", "full_suite": true,
    "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } } } },
  "suites": { "one": { "runner": "aaa" } } } }
JSON

  run testing__run_impacted '["lib", "lib.alpha"]' '["lib/log/api.sh", "lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "area lib is tagged full_suite, reached through lib/log/api.sh -- running the full suite"

  run shaped "$(the_record)" reason .selection.reason widened_by .selection.widened_by
  assert_success
  assert_struct '{"reason":"full_suite_area","widened_by":[{"area":"lib","files":["lib/log/api.sh"]}]}'
}

@test "run_impacted: a full_suite area picked by its label alone is named with no files" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "lib": { "source": "lib", "full_suite": true,
    "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } } } },
  "suites": { "one": { "runner": "aaa" } } } }
JSON

  run testing__run_impacted '["lib", "lib.alpha"]' '["lib/alpha/one.sh"]'
  assert_success
  assert_output --partial "area lib is tagged full_suite, reached by its label alone"

  run json_at "$(the_record)" .selection.widened_by
  assert_success
  assert_struct '[{"area":"lib","files":[]}]'
}

@test "run_impacted: a non-full_suite area selects per-area, never run_all" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
}

@test "run_impacted: area/new with no net-new files runs every suite in full" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa" },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '["new"]'
  assert_success
  assert_output --partial "area/new with no net-new files"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: a purely net-new review runs only the added files' own derived tests" {
  setup_proj
  make_file "lib/newmod/foo.sh"   # added, under no area
  make_file "test/foo.bats"       # its filename-derived test (also added)
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["new"]' \
    '["lib/newmod/foo.sh","test/foo.bats"]' '["lib/newmod/foo.sh","test/foo.bats"]'
  assert_success
  assert_output --partial "purely net-new"
  assert_equal "$(cat "$AAA_LOG")" "test/foo.bats"
}

@test "run_impacted: net-new files no runner claims floor to the full suite" {
  setup_proj
  make_file "docs/guide.md"       # added, unmapped, no runner derives a test for it
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '["new"]' '["docs/guide.md"]' '["docs/guide.md"]'
  assert_success
  assert_output --partial "no runner claims"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: an edited unmapped file (mapping drift) runs the full suite" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa" },
    "two": { "runner": "bbb" } } } }
JSON
  # An area label is present (so the zero-labels guard does not fire first); the
  # edited README is unmapped and not added, so it is drift.
  run testing__run_impacted '["alpha"]' '["README.md"]' '[]'
  assert_success
  assert_output --partial "mapping drift"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: a net-new file alongside edited code folds into the full suite" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/foo.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  # foo.sh added but unmapped; one.sh edited -> not purely net-new.
  run testing__run_impacted '["alpha","new"]' \
    '["lib/newmod/foo.sh","lib/alpha/one.sh"]' '["lib/newmod/foo.sh"]'
  assert_success
  assert_output --partial "alongside edited code"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
}

@test "run_impacted: a net-new review also runs an impacted mapped area's tests" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "lib/newmod/foo.sh"
  make_file "test/foo.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  run testing__run_impacted '["alpha","new"]' \
    '["lib/alpha/one.sh","lib/newmod/foo.sh","test/one.bats","test/foo.bats"]' \
    '["lib/alpha/one.sh","lib/newmod/foo.sh","test/one.bats","test/foo.bats"]'
  assert_success
  assert_output --partial "purely net-new"
  assert_equal "$(cat "$AAA_LOG")" "test/foo.bats test/one.bats"
}

@test "labels_force_full: true when the testing/full-suite label is present" {
  assert_equal "$(testing__labels_force_full '["type/feature","testing/full-suite","area/lib"]')" true
}

@test "labels_force_full: false when the testing/full-suite label is absent" {
  assert_equal "$(testing__labels_force_full '["type/feature","area/lib","area/new"]')" false
}

@test "run_impacted: TESTING_FULL_SUITE forces the full suite over per-area selection" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "two": { "runner": "bbb" } } } }
JSON
  export TESTING_FULL_SUITE=1

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_output --partial "full suite forced"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: force_full in the options forces the full suite over per-area selection" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '["alpha"]' '[]' '[]' '{"force_full":true}'
  assert_success
  assert_output --partial "full suite forced"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_impacted: an areas config with no area/* labels runs every suite in full" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "one": { "runner": "aaa" },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '[]'
  assert_success
  assert_output --partial "no area/* labels"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_all_frameworks: runs every registered framework's run_all" {
  run testing__run_all_frameworks
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "run_all_frameworks: a failing framework fails the result but others still run" {
  # A fourth adapter whose run_all fails, registered for this test only.
  eee_run_selected() { shift; return 0; }
  eee_run_all() { return 1; }
  eee_suite_schema() { __stub_suite_schema eee; }
  eee_suite_defaults() { echo '{}'; }
  testing__register_adapter eee

  run testing__run_all_frameworks
  assert_failure
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
}

@test "config_changed: true when the diff includes the inline config (manifest.json)" {
  setup_proj
  echo '{ "testing": { "areas": { "alpha": { "source": "lib/alpha" } } } }' > "$TEST_PROJ/manifest.json"

  run testing__config_changed '["lib/alpha/one.sh","manifest.json"]'
  assert_success
}

@test "config_changed: false when the diff misses the config file" {
  setup_proj
  echo '{ "testing": { "areas": { "alpha": { "source": "lib/alpha" } } } }' > "$TEST_PROJ/manifest.json"

  run testing__config_changed '["lib/alpha/one.sh"]'
  assert_failure
}

@test "config_changed: a sibling testmap.json is the config, not manifest.json" {
  setup_proj
  echo '{ "org": "test" }' > "$TEST_PROJ/manifest.json"
  echo '{ "areas": { "alpha": { "source": "lib/alpha" } } }' > "$TEST_PROJ/testmap.json"

  run testing__config_changed '["testmap.json"]'
  assert_success

  # A manifest.json edit that does not change the testmap must NOT trip the guard.
  run testing__config_changed '["manifest.json"]'
  assert_failure
}

@test "config_changed: false when the repo has no testing config" {
  setup_proj
  echo '{ "org": "test" }' > "$TEST_PROJ/manifest.json"

  run testing__config_changed '["manifest.json"]'
  assert_failure
}

@test "run_impacted: a changed testing config with no base to compare against runs every suite in full, and the record says so" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": {
    "one": { "runner": "aaa" },
    "two": { "runner": "bbb" } } } }
JSON

  run testing__run_impacted '["alpha"]' '["lib/alpha/one.sh","manifest.json"]'
  assert_success
  assert_output --partial "testing config (manifest.json) remapped"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit)")" '{"reason":"config_changed","config_edit":"remapping"}'
  assert_equal "$(json_at "$(the_record)" '.selection.remapped[0]')" "\"the config at the review's base is unknown\""
}

@test "run_impacted: a non-config change selects per-area, never run_all" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]' '["lib/alpha/one.sh"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
}

@test "run_impacted: with no changed paths the config guard is inert" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
}

# A review that edits the testing config: the config as it stands at the
# review's base, handed to the dispatcher in the options, and the head config
# written to the project so areas__load_areas_config reads it.
BASE_CONFIG='{ "dispatch": false,
  "areas": {
    "alpha": { "source": "lib/alpha", "full_suite": false },
    "testmap": { "source": "manifest.json", "tests": {} } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } }'

base_config_options() {
  @obj __base_config_options__out '.base_config' "$BASE_CONFIG"
  println "$__base_config_options__out"
}

# Writes the manifest of the review's head, whose testing config is $1.
write_head_config() {
  printf '{ "testing": %s }\n' "$1" > "$TEST_PROJ/manifest.json"
}

@test "run_impacted: a config edit that only adds an area selects, with the added area's tests joined in" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.beta '{ "source": "lib/beta", "full_suite": false }')"

  run testing__run_impacted '["testmap"]' '["lib/beta/two.sh","manifest.json"]' '["lib/beta/two.sh"]' "$(base_config_options)"
  assert_success
  assert_output --partial "changed additively, adding area(s) beta"
  assert_equal "$(cat "$AAA_LOG")" "test/two.bats"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit)")" '{"reason":"impacted_areas","config_edit":"additive"}'
}

@test "run_impacted: a config edit that remaps an area selects that area with the labels, and the record names the remapping" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.alpha.source '"lib"')"

  run testing__run_impacted '["testmap"]' '["manifest.json"]' '[]' "$(base_config_options)"
  assert_success
  assert_output --partial "remapped: area alpha remapped -- selecting the remapped areas"
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit remapped)")" '{"reason":"impacted_areas","config_edit":"remapping","remapped":["area alpha remapped"]}'
}

@test "run_impacted: a removed area's paths select the area that claims them at head" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$(struct_without "$BASE_CONFIG" .areas alpha)" .areas.lib '{ "source": "lib", "full_suite": false }')"

  run testing__run_impacted '["testmap"]' '["manifest.json"]' '[]' "$(base_config_options)"
  assert_success
  assert_output --partial "remapped: area alpha removed -- selecting the remapped areas"
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" config_edit remapped)")" '{"config_edit":"remapping","remapped":["area alpha removed"]}'
}

@test "run_impacted: a config edit that changes a suite keeps the full suite, and the record names the edit" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .suites.unit.glob '"*.sh"')"

  run testing__run_impacted '["testmap"]' '["manifest.json"]' '[]' "$(base_config_options)"
  assert_success
  assert_output --partial "remapped: suite unit changed -- running the full suite"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit remapped)")" '{"reason":"config_changed","config_edit":"remapping","remapped":["suite unit changed"]}'
}

@test "run_impacted: an added area still gains the tests of the existing areas that load it" {
  setup_proj
  make_file "lib/alpha/one.sh"
  printf '. lib/beta/two.sh\n' > "$TEST_PROJ/lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.beta '{ "source": "lib/beta", "full_suite": false }')"

  # Only the new module and the config are in the diff; alpha loads beta, so
  # beta's selection carries alpha's tests through the import graph.
  run testing__run_impacted '["testmap"]' '["lib/beta/two.sh","manifest.json"]' '["lib/beta/two.sh"]' "$(base_config_options)"
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats test/two.bats"
}

@test "run_impacted: an impacted area gains the tests of the areas that load it, labelled or not" {
  setup_proj
  make_file "lib/alpha/one.sh"
  printf '. lib/beta/two.sh\n' > "$TEST_PROJ/lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false }, "beta": { "source": "lib/beta", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["beta"]' '["lib/beta/two.sh"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats test/two.bats"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason areas)")" '{"reason":"impacted_areas","areas":["beta"]}'
}

@test "run_impacted: an untested importer does not widen the run; only the impacted area's own gap does" {
  setup_proj
  make_file "lib/alpha/one.sh"
  printf '. lib/beta/two.sh\n' > "$TEST_PROJ/lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false }, "beta": { "source": "lib/beta", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["beta"]' '["lib/beta/two.sh"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/two.bats"
}

@test "run_impacted: own in the options runs the named area's own tests and none of its importers'" {
  setup_proj
  make_file "lib/alpha/one.sh"
  printf '. lib/beta/two.sh\n' > "$TEST_PROJ/lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false }, "beta": { "source": "lib/beta", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["beta"]' '[]' '[]' '{"own":true}'
  assert_success
  assert_output --partial "running the named areas' own tests, none of their importers'"
  assert_equal "$(cat "$AAA_LOG")" "test/two.bats"
}

@test "run_impacted: without own, the named area's importers bring their tests" {
  setup_proj
  make_file "lib/alpha/one.sh"
  printf '. lib/beta/two.sh\n' > "$TEST_PROJ/lib/alpha/one.sh"
  make_file "lib/beta/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false }, "beta": { "source": "lib/beta", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["beta"]'
  assert_success
  assert_output --partial "running the tests the impacted areas select"
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats test/two.bats"
}

@test "run_impacted: a config edit that remaps an area to a source with no files widens on the untested area, and the record names the edit" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.alpha.source '"lib/alpha2"')"

  # The remapping reaches alpha alone, so the run selects it; alpha's new
  # source has no files, so the untested-area invariant widens the run, and
  # the record still names the edit that led there.
  run testing__run_impacted '["alpha"]' '["manifest.json"]' '[]' "$(base_config_options)"
  assert_success
  assert_output --partial "remapped: area alpha remapped"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit)")" '{"reason":"untested_area","config_edit":"remapping"}'
}

@test "run_impacted: a config edit with no base to compare against runs every suite in full" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.beta '{ "source": "lib/beta", "full_suite": false }')"

  run testing__run_impacted '["alpha"]' '["manifest.json"]'
  assert_success
  assert_output --partial "the config at the review's base is unknown"
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(json_at "$(the_record)" .selection.reason)" '"config_changed"'
}

@test "run_impacted: an additive config edit still widens on the invariants that follow it" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  write_head_config "$(struct_with "$BASE_CONFIG" .areas.alpha.tests '{ "unit": ["test/one.bats"] }')"

  # A test added to an existing area is additive and joins no area in, so with
  # no area/* labels the run still widens: zero labels never means zero tests.
  run testing__run_impacted '[]' '["manifest.json"]' '[]' "$(base_config_options)"
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "RUN_ALL"
  assert_equal "$(json_of "$(picked "$(json_at "$(the_record)" .selection)" reason config_edit)")" '{"reason":"no_labels","config_edit":"additive"}'
}

# The record the run under test wrote.
the_record() {
  cat "$TESTING_METRICS_DIR"/*.json
}

no_record_written() {
  [ -z "$(ls -A "$TESTING_METRICS_DIR" 2>/dev/null)" ]
}

# Runs the command as shard $1 of $2, the way GitLab tells a parallel job its
# place.
as_shard() {
  local index="$1" total="$2"
  shift 2
  CI_NODE_INDEX="$index" CI_NODE_TOTAL="$total" "$@"
}

@test "run_impacted: one of several shards runs its share of a full suite's files through run_selected, and a suite with no file layout on the first shard only" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  make_file "test/three.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "crate": { "runner": "bbb" } } } }
JSON

  run as_shard 1 2 testing__run_impacted '["new"]'
  assert_success
  assert_output --partial "shard 1/2: 2 of 3 file(s)"
  assert_equal "$(cat "$AAA_LOG")" "test/one.bats test/two.bats"
  assert_equal "$(cat "$BBB_LOG")" "RUN_ALL"

  rm -f "$AAA_LOG" "$BBB_LOG"
  run as_shard 2 2 testing__run_impacted '["new"]'
  assert_success
  assert_output --partial "shard 2/2: 1 of 3 file(s)"
  assert_output --partial "shard 1 runs it, this one leaves it"
  assert_equal "$(cat "$AAA_LOG")" "test/three.bats"
  [ ! -f "$BBB_LOG" ]
}

@test "run_impacted: a shard's record of a full suite counts its share against the suite's total, and the suite it left counts nothing" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": {
    "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "crate": { "runner": "bbb" } } } }
JSON

  run as_shard 2 2 testing__run_impacted '["new"]'
  assert_success

  record="$(the_record)"
  assert_equal "$(json_at "$record" .run.shard)" '{"index":2,"total":2}'
  assert_equal "$(picked_each "$(json_at "$record" .suites)" suite selected total status)" \
    '[{"suite":"crate","selected":null,"total":null,"status":"passed"},{"suite":"unit","selected":1,"total":2,"status":"passed"}]'
}

@test "run_impacted: one of several shards runs its share of a narrowed selection, and a shard dealt nothing records that it ran nothing" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "lib/alpha/two.sh"
  make_file "test/one.bats"
  make_file "test/two.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run as_shard 2 2 testing__run_impacted '["alpha"]'
  assert_success
  assert_equal "$(cat "$AAA_LOG")" "test/two.bats"

  run shaped "$(the_record)" selected .selection.selected tests '.suites[0].tests'
  assert_success
  assert_struct '{"selected":1,"tests":["test/two.bats"]}'

  rm -f "$AAA_LOG" "$TESTING_METRICS_DIR"/*.json
  run as_shard 3 3 testing__run_impacted '["alpha"]'
  assert_success
  assert_output --partial "has no selected tests; skipping"
  [ ! -f "$AAA_LOG" ]

  run shaped "$(the_record)" selected .selection.selected tests '.suites[0].tests'
  assert_success
  assert_struct '{"selected":0,"tests":[]}'
}

@test "run_impacted: a narrowed run records the decision and what it selected" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason areas .selection.areas selected .selection.selected total .selection.total tests '.suites[0].tests'
  assert_success
  assert_struct '{"mode":"selected","reason":"impacted_areas","areas":["alpha"],"selected":1,"total":1,"tests":["test/one.bats"]}'
}

@test "run_impacted: a run widened by missing labels records why" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa" } } } }
JSON

  run testing__run_impacted '[]'
  assert_success

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason
  assert_success
  assert_struct '{"mode":"full_suite","reason":"no_labels"}'
}

@test "run_impacted: a repo with no testing config still records its run" {
  setup_proj
  echo '{}' > "$TEST_PROJ/manifest.json"

  run testing__run_impacted '[]'
  assert_success

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason dispatch .run.dispatch
  assert_success
  assert_struct '{"mode":"full_suite","reason":"no_config","dispatch":false}'
}

@test "run_impacted: a run that found nothing to run records that, with a row per suite saying it ran nothing" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "tests": {} } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  record="$(the_record)"
  assert_equal "$(shaped "$record" mode .selection.mode reason .selection.reason selected .selection.selected)" \
    '{"mode":"none","reason":"no_impacted_tests","selected":0}'
  assert_equal "$(picked_each "$(json_at "$record" .suites)" suite selected tests escape_key)" \
    '[{"suite":"unit","selected":0,"tests":[],"escape_key":"file-path"}]'
}

# The record exists to prove selection was measured before it was trusted, so
# dispatch being on or off is part of it.
@test "run_impacted: label-driven dispatch being enabled is recorded" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": true,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run json_at "$(the_record)" .run.dispatch
  assert_success
  assert_output 'true'
}

@test "run_impacted: a failing suite is recorded as a failed run" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  testing__register_adapter fff
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "fff", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_failure

  run shaped "$(the_record)" run .run.status suite '.suites[0].status'
  assert_success
  assert_struct '{"run":"failed","suite":"failed"}'
}

@test "run_impacted: a second call in the same shell writes its own record" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  CI_JOB_ID=1 testing__run_impacted '["alpha"]'
  CI_JOB_ID=2 testing__run_impacted '[]'

  records="$(testing__metrics__records)"
  assert_equal "$(plucked "$records" .selection.mode)" '["selected","full_suite"]'
  assert_equal "$(count_at "$records" '.[0].suites')" 1
  assert_equal "$(count_at "$records" '.[1].suites')" 1
}

@test "run_impacted: a config it could not validate is not recorded as a run" {
  setup_proj
  make_file "lib/alpha/one.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "ghost" } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_failure

  run no_record_written
  assert_success
}

@test "attach_reached: a resolver that answers with nothing fails rather than running nothing" {
  testing__attach_tests() { printf '\n'; }

  @obj empty
  @obj first
  @false no
  run __testing__dispatch__attach_reached "$empty" '["actions"]' "$first" "$no"
  assert_failure
  assert_output --partial "produced no selection"
}

@test "attach_reached: a resolver that answers with garbage fails rather than running nothing" {
  testing__attach_tests() { printf 'jq: error: not json\n'; }

  @obj empty
  @obj first
  @false no
  run __testing__dispatch__attach_reached "$empty" '["actions"]' "$first" "$no"
  assert_failure
  assert_output --partial "produced no selection"
}

@test "plan_scoped: an empty but valid selection is a no-op plan, not a failure" {
  skip "quarantined by OPS-1309 until OPS-1266: flakes under load in the full suite"
  @obj empty
  @obj first
  @obj second
  run __testing__dispatch__plan_scoped "$empty" "$first" "$second" '["actions"]'
  assert_success
  assert_output --partial "nothing to run"
}

# A runner keyed by package for the escape join: its rows carry the packages
# the selected files narrow the run to.
ccc_run_selected() { shift; printf '%s\n' "$*" >> "$AAA_LOG"; return 0; }
ccc_run_all() { :; }
ccc_suite_schema() { __stub_suite_schema ccc; }
ccc_suite_defaults() { echo '{}'; }
ccc_strategies() { echo '["filename"]'; }
ccc_escape_key() { echo "package"; }
ccc_selected_packages() { shift; echo '["pkg_one"]'; }
ccc_junit_path() { echo "$TEST_TMP/junit/junit.xml"; }

@test "run_impacted: a narrowed row names the runner's escape key" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run picked "$(json_at "$(the_record)" '.suites[0]')" escape_key packages
  assert_success
  assert_struct '{"escape_key":"file-path","packages":null}'
}

@test "run_impacted: a package-keyed row carries the packages the files narrowed to" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "crates/one.rs"
  testing__register_adapter ccc
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "engine": { "runner": "ccc", "root": "crates", "glob": "*.rs", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run picked "$(json_at "$(the_record)" '.suites[0]')" suite escape_key packages tests
  assert_success
  assert_struct '{"suite":"engine","escape_key":"package","packages":["pkg_one"],"tests":["crates/one.rs"]}'
}

@test "run_impacted: a suite selection skipped records that it ran nothing" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": {
    "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] },
    "spec": { "runner": "aaa", "root": "spec", "glob": "*.spec", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run cat "$AAA_LOG"
  assert_output "test/one.bats"

  run picked_each "$(json_at "$(the_record)" .suites)" suite selected status tests escape_key
  assert_success
  assert_struct '[{"suite":"spec","selected":0,"status":"passed","tests":[],"escape_key":"file-path"},{"suite":"unit","selected":1,"status":"passed","tests":["test/one.bats"],"escape_key":"file-path"}]'
}

@test "run_impacted: a row counts the flaky tests the run's report marked" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "crates/one.rs"
  testing__register_adapter ccc
  mkdir -p "$TEST_TMP/junit"
  cat > "$TEST_TMP/junit/junit.xml" <<'XML'
<testsuites>
  <testsuite name="pkg_one">
    <testcase name="a" classname="pkg_one"><flakyFailure>x</flakyFailure></testcase>
    <testcase name="b" classname="pkg_one"><flakyFailure>x</flakyFailure></testcase>
    <testcase name="c" classname="pkg_one"/>
  </testsuite>
</testsuites>
XML
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "engine": { "runner": "ccc", "root": "crates", "glob": "*.rs", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run picked "$(json_at "$(the_record)" '.suites[0]')" flaky status
  assert_success
  assert_struct '{"flaky":2,"status":"passed"}'
}

@test "run_impacted: a row whose run left no report carries no flaky count" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "crates/one.rs"
  testing__register_adapter ccc
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha", "full_suite": false } },
  "suites": { "engine": { "runner": "ccc", "root": "crates", "glob": "*.rs", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha"]'
  assert_success

  run has_member "$(the_record)" '.suites[0]' flaky
  assert_output 'false'
}

# A ground_truth selector registered for one test: it claims stray.sh, which
# no area covers, and selects test/z.bats for it.
load_claiming_selector() {
  @selector.ggg() {
    @confidence() { printf 'ground_truth\n'; }
    @select() { @arr __load_claiming_selector__unit test/z.bats; @obj __load_claiming_selector__tests '.unit' "$__load_claiming_selector__unit"; @arr __load_claiming_selector__claimed stray.sh; @arr __load_claiming_selector__value stray.sh; @difference __load_claiming_selector__unclaimed "$1" "$__load_claiming_selector__value"; @obj __select__out '.tests' "$__load_claiming_selector__tests" '.claimed' "$__load_claiming_selector__claimed" '.unclaimed' "$__load_claiming_selector__unclaimed"; println "$__select__out"; }
  }
  testing__selectors__load ggg
}

# An advisory selector: it claims stray.sh too, and adds test/adv.bats.
load_advisory_selector() {
  @selector.jjj() {
    @confidence() { printf 'advisory\n'; }
    @select() { @arr __load_advisory_selector__unit test/adv.bats; @obj __load_advisory_selector__tests '.unit' "$__load_advisory_selector__unit"; @arr __load_advisory_selector__claimed stray.sh; @arr __load_advisory_selector__unclaimed; @obj __select__out '.tests' "$__load_advisory_selector__tests" '.claimed' "$__load_advisory_selector__claimed" '.unclaimed' "$__load_advisory_selector__unclaimed"; println "$__select__out"; }
  }
  testing__selectors__load jjj
}

@test "plan: with no trace map the area selector plans as the areas do, and the plan says what each selector claimed and contributed" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh"]' 2>/dev/null)"
  assert_equal "$(picked "$plan" mode reason selected)" '{"mode":"selected","reason":"impacted_areas","selected":{"unit":["test/one.bats"]}}'
  assert_equal "$(json_at "$plan" .selectors)" '[{"id":"areas","confidence":"prior","mode":"active","claimed":["lib/alpha/one.sh"],"tests":{"unit":["test/one.bats"]}},{"id":"trace","confidence":"ground_truth","mode":"active","claimed":[],"tests":{}}]'
}

@test "plan: a file a ground_truth selector claims is not mapping drift, and its tests join the union" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "stray.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  load_claiming_selector

  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh","stray.sh"]' 2>/dev/null)"
  assert_equal "$(picked "$plan" mode reason selected)" '{"mode":"selected","reason":"impacted_areas","selected":{"unit":["test/one.bats","test/z.bats"]}}'
  assert_equal "$(plucked "$(json_at "$plan" .selectors)" .id)" '["areas","trace","ggg"]'
}

@test "plan: a selector the config sets to shadow is recorded and composed into nothing" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "stray.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false, "selectors": { "ggg": "shadow" },
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  load_claiming_selector

  # ggg claims stray.sh, but in shadow, so the edit is still drift.
  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh","stray.sh"]' 2>/dev/null)"
  assert_equal "$(picked "$plan" mode reason)" '{"mode":"full_suite","reason":"mapping_drift"}'
  @member selectors "$plan" .selectors
  @filter of_ggg "$selectors" silt__text_is .id ggg
  assert_equal "$(picked "$(json_at "$of_ggg" '.[0]')" mode claimed)" '{"mode":"shadow","claimed":["stray.sh"]}'

  # Its tests stay out of the union too.
  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh"]' 2>/dev/null)"
  assert_equal "$(json_at "$plan" .selected)" '{"unit":["test/one.bats"]}'
}

@test "plan: a selector set to a mode outside the set fails the plan, naming the word" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false, "selectors": { "areas": "loud" },
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run --separate-stderr testing__plan '["alpha"]' '["lib/alpha/one.sh"]'
  assert_failure
  [[ "$stderr" == *"selector 'areas' is set to mode 'loud'"* ]]
}

@test "plan: when the ground truth claims every changed file, the areas' tests are left out of the run" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "stray.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  # A ground truth claiming every changed file: the areas' test/one.bats
  # is left out, and only what the ground truth selects runs.
  @selector.hhh() {
    @confidence() { printf 'ground_truth\n'; }
    @select() { @arr unit test/z.bats; @obj tests '.unit' "$unit"; @arr unclaimed; @obj __select__out '.tests' "$tests" '.claimed' "$1" '.unclaimed' "$unclaimed"; println "$__select__out"; }
  }
  testing__selectors__load hhh

  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh"]' 2>/dev/null)"
  assert_equal "$(picked "$plan" mode reason selected)" '{"mode":"selected","reason":"impacted_areas","selected":{"unit":["test/z.bats"]}}'
}

@test "plan: an advisory selector adds its tests and is never the reason a file counts as claimed" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "test/one.bats"
  make_file "stray.sh"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON
  load_advisory_selector

  # stray.sh edited: only the advisory selector claims it, so it is drift.
  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh","stray.sh"]' 2>/dev/null)"
  assert_equal "$(picked "$plan" mode reason)" '{"mode":"full_suite","reason":"mapping_drift"}'

  # Nothing unclaimed: the advisory tests join the union.
  plan="$(testing__plan '["alpha"]' '["lib/alpha/one.sh"]' 2>/dev/null)"
  assert_equal "$(json_at "$plan" .selected)" '{"unit":["test/adv.bats","test/one.bats"]}'
}

@test "run_suite: runs the named suite in full through its runner and nothing else" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa" }, "other": { "runner": "bbb" } } } }
JSON

  run testing__run_suite other
  assert_success
  assert_output --partial "running full suite 'other' via runner 'bbb'"

  run cat "$BBB_LOG"
  assert_output "RUN_ALL"
  [ ! -f "$AAA_LOG" ]
  no_record_written
}

@test "run_suite: with files, runs those files through the suite's runner and nothing else" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa" }, "other": { "runner": "bbb" } } } }
JSON

  run testing__run_suite unit test/a.bats test/b.bats
  assert_success
  assert_output --partial "running suite 'unit' via runner 'aaa' (2 file(s))"

  run cat "$AAA_LOG"
  assert_output "test/a.bats test/b.bats"
  [ ! -f "$BBB_LOG" ]
  no_record_written
}

@test "run_suite: a suite that fails fails the call" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa" } } } }
JSON
  aaa_run_all() { return 3; }

  run testing__run_suite unit
  assert_failure
}

@test "run_suite: an unknown suite names the ones the config has" {
  setup_proj
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" } },
  "suites": { "unit": { "runner": "aaa" } } } }
JSON

  run testing__run_suite ghost
  assert_failure
  assert_output --partial "no suite 'ghost' in the testing config (suites: unit)"
}

@test "run_impacted: an impacted area that is code with no tests widens to the full suite" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "builtins/int.op.sh"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" }, "builtins": { "source": "builtins" } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha","builtins"]'
  assert_success
  assert_output --partial "untested area(s) builtins"

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason
  assert_success
  assert_struct '{"mode":"full_suite","reason":"untested_area"}'
}

@test "run_impacted: an impacted area declared inert beside a tested one narrows as usual" {
  setup_proj
  make_file "lib/alpha/one.sh"
  make_file "docs/a.md"
  make_file "test/one.bats"
  cat > "$TEST_PROJ/manifest.json" <<'JSON'
{ "testing": { "dispatch": false,
  "areas": { "alpha": { "source": "lib/alpha" }, "docs": { "source": "docs", "tests": {} } },
  "suites": { "unit": { "runner": "aaa", "root": "test", "glob": "*.bats", "discovery": ["filename"] } } } }
JSON

  run testing__run_impacted '["alpha","docs"]'
  assert_success

  run shaped "$(the_record)" mode .selection.mode reason .selection.reason selected .selection.selected
  assert_success
  assert_struct '{"mode":"selected","reason":"impacted_areas","selected":1}'
}
