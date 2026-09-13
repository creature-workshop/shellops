#!/usr/bin/env bats
# Covers lib/promotion/api.sh: the promotion kind, the default ladder shellops
# ships, what a tag at each rung points to at each site, the rung a version
# sits on, and the kind carrying a ladder of any shape: fewer rungs, other
# sites, and targets that are deployments rather than branches.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/promotion/api.sh"
}

load_fixture_ladders() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$TEST_DIR/fixtures/promotion/cloud.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion_load_ladders "$BATS_TEST_TMPDIR"
}

@test "promotion_names: every promotion plugin under lib, default among them" {
  run promotion_names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.promotion.op.sh' | wc -l)"
  assert_equal "$(@get "$output" '.[0]')" default
}

@test "every ladder answers the required role, targets" {
  __missing=""
  for __name in $(@join "$(promotion_names)" ' '); do
    command -v "$(kinds_fn "$__name" targets)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

@test "promotion_targets: the default ladder's table, rung by rung" {
  assert_equal "$(promotion_targets default dev)" "{}"
  assert_equal "$(promotion_targets default alpha)" "{}"
  assert_equal "$(jq -c . <<< "$(promotion_targets default beta)")" '{"internal":["staging"],"staging":["main"]}'
  assert_equal "$(jq -c . <<< "$(promotion_targets default rc)")" '{"internal":["staging","preview"],"staging":["main"],"public":["preview"]}'
  assert_equal "$(jq -c . <<< "$(promotion_targets default stable)")" '{"internal":["staging","preview","released"],"staging":["main"],"public":["preview","main"]}'
}

@test "promotion_target: at the internal forges, what a tag at each rung points to" {
  assert_equal "$(promotion_target default dev internal)" "null"
  assert_equal "$(promotion_target default alpha internal)" "null"
  assert_equal "$(jq -c . <<< "$(promotion_target default beta internal)")" '["staging"]'
  assert_equal "$(jq -c . <<< "$(promotion_target default rc internal)")" '["staging","preview"]'
  assert_equal "$(jq -c . <<< "$(promotion_target default stable internal)")" '["staging","preview","released"]'
}

@test "promotion_target: the staging and public forges" {
  assert_equal "$(promotion_target default alpha staging)" "null"
  assert_equal "$(jq -c . <<< "$(promotion_target default beta staging)")" '["main"]'
  assert_equal "$(jq -c . <<< "$(promotion_target default stable staging)")" '["main"]'
  assert_equal "$(promotion_target default beta public)" "null"
  assert_equal "$(jq -c . <<< "$(promotion_target default rc public)")" '["preview"]'
  assert_equal "$(jq -c . <<< "$(promotion_target default stable public)")" '["preview","main"]'
}

@test "promotion_target: a site the rung points nothing at is null" {
  assert_equal "$(promotion_target default rc mirror)" "null"
}

@test "promotion_targets and promotion_target: a rung the ladder does not climb is refused" {
  run promotion_targets default nightly
  assert_failure
  assert_output --partial "not 'nightly'"

  run promotion_target default nightly internal
  assert_failure
  assert_output --partial "not 'nightly'"
}

@test "promotion_rung_of_version: a prerelease sits on its channel, a clean version on stable" {
  assert_equal "$(promotion_rung_of_version 1.2.0-beta.1)" beta
  assert_equal "$(promotion_rung_of_version 1.2.0)" stable

  run promotion_rung_of_version nope
  assert_failure
}

@test "promotion_load_ladders: a ladder from another root loads and is its own" {
  load_fixture_ladders

  run kinds_registered promotion short
  assert_output true
  assert_equal "$(jq -c . <<< "$(promotion_targets short stable)")" '{"internal":["preview","released"]}'
  assert_equal "$(jq -c . <<< "$(promotion_target short rc internal)")" '["preview"]'
  assert_equal "$(promotion_targets short dev)" "{}"
}

@test "a ladder climbs the rungs it answers: fewer than the default, and a rung it lacks is refused by name" {
  load_fixture_ladders

  run promotion_targets short beta
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."

  run promotion_targets cloud dev
  assert_failure
  assert_output --partial "The cloud ladder climbs rc and stable, not 'dev'."
}

@test "a ladder names its own sites, and a target is whatever the ladder puts there: a deployment, not a branch list" {
  load_fixture_ladders

  assert_equal "$(jq -c . <<< "$(promotion_targets cloud stable)")" '{"production":{"datacenter":"fra1","platform":"digitalocean"}}'
  assert_equal "$(@typeof "$(promotion_target cloud rc staging)")" object
  assert_equal "$(@get "$(promotion_target cloud rc staging)" '.platform')" aws
  assert_equal "$(promotion_target cloud rc production)" "null"
}

@test "promotion_describe: one line per ladder, name then summary" {
  run promotion_describe
  assert_success
  assert_line --partial "default"
  assert_line --partial "dev, alpha, beta, rc, stable"
}
