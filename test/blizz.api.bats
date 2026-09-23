#!/usr/bin/env bats

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/blizz/api.sh"
}

@test "blizz__triage_enabled: true when triage is true" {
  run blizz__triage_enabled '{"blizz":{"triage":true}}'
  assert_success
}

@test "blizz__triage_enabled: false when triage is false" {
  run blizz__triage_enabled '{"blizz":{"triage":false}}'
  assert_failure
}

@test "blizz__triage_enabled: false when blizz key is missing" {
  run blizz__triage_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz__triage_enabled: false when blizz is empty object" {
  run blizz__triage_enabled '{"blizz":{}}'
  assert_failure
}

@test "blizz__triage_enabled: unaffected by other blizz fields" {
  run blizz__triage_enabled '{"blizz":{"review":true,"development":true}}'
  assert_failure
}

@test "blizz__review_enabled: true when review is true" {
  run blizz__review_enabled '{"blizz":{"review":true}}'
  assert_success
}

@test "blizz__review_enabled: false when review is false" {
  run blizz__review_enabled '{"blizz":{"review":false}}'
  assert_failure
}

@test "blizz__review_enabled: false when blizz key is missing" {
  run blizz__review_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz__review_enabled: unaffected by other blizz fields" {
  run blizz__review_enabled '{"blizz":{"triage":true,"development":true}}'
  assert_failure
}

@test "blizz__development_enabled: true when development is true" {
  run blizz__development_enabled '{"blizz":{"development":true}}'
  assert_success
}

@test "blizz__development_enabled: false when development is false" {
  run blizz__development_enabled '{"blizz":{"development":false}}'
  assert_failure
}

@test "blizz__development_enabled: false when blizz key is missing" {
  run blizz__development_enabled '{"description":"no blizz here"}'
  assert_failure
}

@test "blizz__development_enabled: unaffected by other blizz fields" {
  run blizz__development_enabled '{"blizz":{"triage":true,"review":true}}'
  assert_failure
}

@test "all three enabled in a full manifest" {
  local manifest='{"blizz":{"triage":true,"review":true,"development":true},"description":"test"}'
  run blizz__triage_enabled "$manifest"
  assert_success
  run blizz__review_enabled "$manifest"
  assert_success
  run blizz__development_enabled "$manifest"
  assert_success
}

@test "selective opt-in: only triage" {
  local manifest='{"blizz":{"triage":true,"review":false,"development":false}}'
  run blizz__triage_enabled "$manifest"
  assert_success
  run blizz__review_enabled "$manifest"
  assert_failure
  run blizz__development_enabled "$manifest"
  assert_failure
}
