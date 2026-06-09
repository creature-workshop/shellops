#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/blizz/api.sh"
}

# ==========================================================================
# blizz_triage_enabled
# ==========================================================================

@test "blizz_triage_enabled: true when triage is true" {
  run blizz_triage_enabled '{"blizz":{"triage":true}}'
  assert_success
}

@test "blizz_triage_enabled: false when triage is false" {
  run blizz_triage_enabled '{"blizz":{"triage":false}}'
  assert_failure
}

@test "blizz_triage_enabled: false when blizz key is missing" {
  run blizz_triage_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz_triage_enabled: false when blizz is empty object" {
  run blizz_triage_enabled '{"blizz":{}}'
  assert_failure
}

@test "blizz_triage_enabled: unaffected by other blizz fields" {
  run blizz_triage_enabled '{"blizz":{"review":true,"development":true}}'
  assert_failure
}

# ==========================================================================
# blizz_review_enabled
# ==========================================================================

@test "blizz_review_enabled: true when review is true" {
  run blizz_review_enabled '{"blizz":{"review":true}}'
  assert_success
}

@test "blizz_review_enabled: false when review is false" {
  run blizz_review_enabled '{"blizz":{"review":false}}'
  assert_failure
}

@test "blizz_review_enabled: false when blizz key is missing" {
  run blizz_review_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz_review_enabled: unaffected by other blizz fields" {
  run blizz_review_enabled '{"blizz":{"triage":true,"development":true}}'
  assert_failure
}

# ==========================================================================
# blizz_development_enabled
# ==========================================================================

@test "blizz_development_enabled: true when development is true" {
  run blizz_development_enabled '{"blizz":{"development":true}}'
  assert_success
}

@test "blizz_development_enabled: false when development is false" {
  run blizz_development_enabled '{"blizz":{"development":false}}'
  assert_failure
}

@test "blizz_development_enabled: false when blizz key is missing" {
  run blizz_development_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz_development_enabled: unaffected by other blizz fields" {
  run blizz_development_enabled '{"blizz":{"triage":true,"review":true}}'
  assert_failure
}

# ==========================================================================
# combined
# ==========================================================================

@test "all three enabled in a full manifest" {
  local manifest='{"blizz":{"triage":true,"review":true,"development":true},"description":"test"}'
  run blizz_triage_enabled "$manifest"
  assert_success
  run blizz_review_enabled "$manifest"
  assert_success
  run blizz_development_enabled "$manifest"
  assert_success
}

@test "selective opt-in: only triage" {
  local manifest='{"blizz":{"triage":true,"review":false,"development":false}}'
  run blizz_triage_enabled "$manifest"
  assert_success
  run blizz_review_enabled "$manifest"
  assert_failure
  run blizz_development_enabled "$manifest"
  assert_failure
}
