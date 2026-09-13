#!/usr/bin/env bats
# Covers lib/promotion/ladder.sh: the ladder kind, the default ladder shellops
# ships, and the rank and rung lookups the move reads.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/promotion/ladder.sh"
}

load_short_ladder() {
  cp "$TEST_DIR/fixtures/ladder/short.ladder.op.sh" "$BATS_TEST_TMPDIR/"
  ladder_load_ladders "$BATS_TEST_TMPDIR"
}

@test "ladder_names: every ladder plugin under lib, default among them" {
  run ladder_names
  assert_success
  assert_equal "$(@len "$output")" "$(find "$SHELLOPS_DIR/lib" -name '*.ladder.op.sh' | wc -l)"
  assert_equal "$(@get "$output" '.[0]')" default
}

@test "every ladder answers each required role" {
  __missing=""
  for __name in $(@join "$(ladder_names)" ' '); do
    for __role in rungs branches; do
      command -v "$(kinds_fn "$__name" "$__role")" > /dev/null 2>&1 \
        || __missing="$__missing $__name:$__role"
    done
  done
  assert_equal "$__missing" ""
}

@test "ladder_rungs: the default ladder climbs dev, alpha, beta, rc, stable" {
  assert_equal "$(jq -c . <<< "$(ladder_rungs default)")" '["dev","alpha","beta","rc","stable"]'
}

@test "ladder_branches: the default ladder's table at box" {
  assert_equal "$(ladder_branches default box dev)" "[]"
  assert_equal "$(ladder_branches default box alpha)" "[]"
  assert_equal "$(jq -c . <<< "$(ladder_branches default box beta)")" '["staging"]'
  assert_equal "$(jq -c . <<< "$(ladder_branches default box rc)")" '["staging","preview"]'
  assert_equal "$(jq -c . <<< "$(ladder_branches default box stable)")" '["staging","preview","released"]'
}

@test "ladder_branches: the default ladder's table at staging and public" {
  assert_equal "$(ladder_branches default staging alpha)" "[]"
  assert_equal "$(jq -c . <<< "$(ladder_branches default staging beta)")" '["main"]'
  assert_equal "$(jq -c . <<< "$(ladder_branches default staging stable)")" '["main"]'
  assert_equal "$(ladder_branches default public beta)" "[]"
  assert_equal "$(jq -c . <<< "$(ladder_branches default public rc)")" '["preview"]'
  assert_equal "$(jq -c . <<< "$(ladder_branches default public stable)")" '["preview","main"]'
}

@test "ladder_branches: a site the ladder does not know is refused" {
  run ladder_branches default mirror rc
  assert_failure
  assert_output --partial "not 'mirror'"
}

@test "ladder_rank: where a rung sits, and a rung the ladder lacks is named with the rungs it has" {
  assert_equal "$(ladder_rank default dev)" 0
  assert_equal "$(ladder_rank default rc)" 3
  assert_equal "$(ladder_rank default stable)" 4

  run ladder_rank default nightly
  assert_failure
  assert_output --partial "The ladder default has no rung 'nightly'; its rungs are dev, alpha, beta, rc, stable."
}

@test "ladder_rung_of_version: a prerelease sits on its channel, a clean version on the top rung" {
  assert_equal "$(ladder_rung_of_version default 1.2.0-beta.1)" beta
  assert_equal "$(ladder_rung_of_version default 1.2.0)" stable

  run ladder_rung_of_version default nope
  assert_failure
}

@test "ladder_load_ladders: a ladder from another root loads and is its own" {
  load_short_ladder

  run kinds_registered ladder short
  assert_output true
  assert_equal "$(jq -c . <<< "$(ladder_rungs short)")" '["dev","rc","stable"]'
  assert_equal "$(jq -c . <<< "$(ladder_branches short box stable)")" '["preview","released"]'
  assert_equal "$(ladder_rung_of_version short 2.0.0)" stable
}

@test "ladder_rung_of_version: a channel the ladder lacks is refused" {
  load_short_ladder

  run ladder_rung_of_version short 1.2.0-beta.1
  assert_failure
  assert_output --partial "no rung 'beta'"
}

@test "ladder_describe: one line per ladder, name then summary" {
  run ladder_describe
  assert_success
  assert_line --partial "default"
  assert_line --partial "dev, alpha, beta, rc, stable"
}
