#!/usr/bin/env bats

# Validation matrix for the Manifest Schema v2 "testing" block.
#
# Pulls the standalone testing sub-schema out of the static manifest mirror
# (schema/manifest.optional.schema.json) and runs concrete instances through
# shellops' own validator (@validate). Locks down the v2 shape: explicit,
# possibly-nested areas each carrying their own source, plus per-field
# coverage/full_suite inheritance -- and the legacy filesystem-scan shape
# (top-level source/depth, tests-as-array) it replaces.

setup() {
  load helpers/json_setup.bash

  import "$SHELLOPS_DIR/lib/structs/api.sh"

  SCHEMA_DIR="$(mktemp -d)"
  TESTING_SCHEMA="$SCHEMA_DIR/testing.schema.json"

  # The standalone testing sub-schema: the testing block plus the shared $defs
  # (areaNode/coverage) it $refs, hoisted to a self-contained root document.
  jq '{ "$schema": ."$schema", "$defs": ."$defs" } + .properties.testing' \
    "$SHELLOPS_DIR/schema/manifest.optional.schema.json" > "$TESTING_SCHEMA"
}

teardown() {
  rm -rf "$SCHEMA_DIR"
}

# ==========================================================================
# valid v2 instances
# ==========================================================================

@test "valid: areas nest three levels deep, each with its own source" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","areas":{"parser":{"source":"engine/parser","areas":{"ast":{"source":"engine/parser/ast"}}}}}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

@test "valid: full_suite:true coexists with a non-empty tests selection" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","full_suite":true,"tests":{"unit":["test/x.bats"]}}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

@test "valid: a source:null virtual area groups sourced children" {
  run @validate \
    '{"areas":{"group":{"source":null,"areas":{"a":{"source":"lib/a"}}}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

@test "valid: an explicit empty tests:{} marks an inert area" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","tests":{}}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

@test "valid: a default coverage gate plus a per-area min override" {
  run @validate \
    '{"coverage":{"min":90,"mode":"line"},"areas":{"engine":{"source":"engine","coverage":{"min":95}}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

@test "valid: dispatch toggle alongside an areas map and a suites block" {
  run @validate \
    '{"dispatch":true,"areas":{"engine":{"source":"engine"}},"suites":{"unit":{"runner":"bats","root":"test","glob":"*.bats","discovery":["default"]}}}' \
    "$TESTING_SCHEMA"
  assert_success
}

# ==========================================================================
# reserved area name "new"
# ==========================================================================

@test "invalid: the reserved key \"new\" is rejected at the top level" {
  run @validate \
    '{"areas":{"new":{"source":"lib/x"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: the reserved key \"new\" is rejected in a nested areas map" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","areas":{"new":{"source":"engine/new"}}}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

# ==========================================================================
# area-name pattern (^[a-z0-9][a-z0-9-]*$ -- single segment)
# ==========================================================================

@test "invalid: a \"/\" in an area key is rejected" {
  run @validate \
    '{"areas":{"foo/bar":{"source":"lib/x"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a \".\" in an area key is rejected" {
  run @validate \
    '{"areas":{"foo.bar":{"source":"lib/x"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: an uppercase letter in an area key is rejected" {
  run @validate \
    '{"areas":{"Engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

# ==========================================================================
# field-shape regressions vs. the legacy block
# ==========================================================================

@test "invalid: legacy tests-as-array (tests:[]) is rejected" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","tests":[]}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: an empty-string source is rejected (null or non-empty path only)" {
  run @validate \
    '{"areas":{"engine":{"source":""}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a stale top-level source (filesystem-scan remnant) is rejected" {
  run @validate \
    '{"source":"lib","areas":{"engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a stale top-level depth (filesystem-scan remnant) is rejected" {
  run @validate \
    '{"depth":2,"areas":{"engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

# ==========================================================================
# coverage gate bounds + mode enum
# ==========================================================================

@test "invalid: a coverage min above 100 is rejected" {
  run @validate \
    '{"coverage":{"min":101},"areas":{"engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a coverage mode outside line|branch (\"region\") is rejected" {
  run @validate \
    '{"coverage":{"mode":"region"},"areas":{"engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

# ==========================================================================
# typo keys closed off at every nesting level (additionalProperties:false)
# ==========================================================================

@test "invalid: a typo key (\"sources\") on an area node is rejected" {
  run @validate \
    '{"areas":{"engine":{"sources":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a typo key (\"areaz\") on the testing block is rejected" {
  run @validate \
    '{"areaz":{"engine":{"source":"engine"}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}

@test "invalid: a typo key (\"areaz\") on a nested area node is rejected" {
  run @validate \
    '{"areas":{"engine":{"source":"engine","areaz":{"a":{"source":"engine/a"}}}}}' \
    "$TESTING_SCHEMA"
  assert_failure
}
