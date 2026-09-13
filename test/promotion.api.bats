#!/usr/bin/env bats
# Covers lib/promotion/api.sh: the promotion kind, the default ladder shellops
# ships, what a tag at each rung points to at each site, and the rung a
# version sits on.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/promotion/api.sh"
}

load_short_ladder() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$BATS_TEST_TMPDIR/"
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
  assert_equal "$(jq -c . <<< "$(promotion_targets default beta)")" '{"box":["staging"],"staging":["main"]}'
  assert_equal "$(jq -c . <<< "$(promotion_targets default rc)")" '{"box":["staging","preview"],"staging":["main"],"public":["preview"]}'
  assert_equal "$(jq -c . <<< "$(promotion_targets default stable)")" '{"box":["staging","preview","released"],"staging":["main"],"public":["preview","main"]}'
}

@test "promotion_moves: at box, what a tag at each rung moves" {
  assert_equal "$(promotion_moves default box dev)" "[]"
  assert_equal "$(promotion_moves default box alpha)" "[]"
  assert_equal "$(jq -c . <<< "$(promotion_moves default box beta)")" '["staging"]'
  assert_equal "$(jq -c . <<< "$(promotion_moves default box rc)")" '["staging","preview"]'
  assert_equal "$(jq -c . <<< "$(promotion_moves default box stable)")" '["staging","preview","released"]'
}

@test "promotion_moves: the staging and public duos" {
  assert_equal "$(promotion_moves default staging alpha)" "[]"
  assert_equal "$(jq -c . <<< "$(promotion_moves default staging beta)")" '["main"]'
  assert_equal "$(jq -c . <<< "$(promotion_moves default staging stable)")" '["main"]'
  assert_equal "$(promotion_moves default public beta)" "[]"
  assert_equal "$(jq -c . <<< "$(promotion_moves default public rc)")" '["preview"]'
  assert_equal "$(jq -c . <<< "$(promotion_moves default public stable)")" '["preview","main"]'
}

@test "promotion_moves: a site the rung points nothing at moves nothing" {
  assert_equal "$(promotion_moves default mirror rc)" "[]"
}

@test "promotion_targets and promotion_moves: a rung the ladder does not climb is refused" {
  run promotion_targets default nightly
  assert_failure
  assert_output --partial "not 'nightly'"

  run promotion_moves default box nightly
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
  load_short_ladder

  run kinds_registered promotion short
  assert_output true
  assert_equal "$(jq -c . <<< "$(promotion_targets short stable)")" '{"box":["preview","released"]}'
  assert_equal "$(jq -c . <<< "$(promotion_moves short box rc)")" '["preview"]'
  assert_equal "$(promotion_targets short dev)" "{}"
}

@test "a ladder refuses a rung it does not climb, naming the ones it does" {
  load_short_ladder

  run promotion_targets short beta
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."
}

@test "promotion_describe: one line per ladder, name then summary" {
  run promotion_describe
  assert_success
  assert_line --partial "default"
  assert_line --partial "dev, alpha, beta, rc, stable"
}
