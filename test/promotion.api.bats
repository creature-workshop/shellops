#!/usr/bin/env bats
# Covers lib/promotion/api.sh: the promotion kind, the default ladder shellops
# ships, the ladder shellops itself climbs from its own scripts, what a tag at
# each rung points to at each site, the rung a version sits on, and the kind
# carrying a ladder of any shape: fewer rungs, other sites, and targets of
# another kind than a branch.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/promotion/api.sh"
  promotion_load_ladders "$SHELLOPS_DIR/.scripts"
}

load_fixture_ladders() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$TEST_DIR/fixtures/promotion/cloud.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion_load_ladders "$BATS_TEST_TMPDIR"
}

@test "promotion_names: every promotion plugin under lib first, default among them, then the project's own" {
  run promotion_names
  assert_success
  assert_equal "$(@get "$output" '.[0]')" default
  run kinds_registered promotion shellops
  assert_output true
}

@test "every ladder answers the required role, targets" {
  __missing=""
  for __name in $(@join "$(promotion_names)" ' '); do
    command -v "$(kinds_fn "$__name" targets)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

# The branches of a site's targets on a ladder, in order: what a table reads as.
branches_at() {
  jq -c '[.[] | .branch]' <<< "$(promotion_targets_at "$1" "$2" "$3")"
}

@test "promotion_targets: the default ladder's one site, forge, rung by rung, every target a forge-branch" {
  assert_equal "$(promotion_targets default dev)" "{}"
  assert_equal "$(promotion_targets default alpha)" "{}"
  assert_equal "$(jq -c . <<< "$(promotion_targets default beta)")" '{"forge":[{"kind":"forge-branch","branch":"staging"}]}'
  assert_equal "$(branches_at default rc forge)" '["staging","preview"]'
  assert_equal "$(branches_at default stable forge)" '["staging","preview","released"]'
  assert_equal "$(jq -c '[.. | .kind? // empty] | unique' <<< "$(promotion_targets default stable)")" '["forge-branch"]'
}

@test "the shellops ladder: ADR 000020's table at the internal forges" {
  assert_equal "$(promotion_targets shellops dev)" "{}"
  assert_equal "$(promotion_targets_at shellops alpha internal)" "[]"
  assert_equal "$(branches_at shellops beta internal)" '["staging"]'
  assert_equal "$(branches_at shellops rc internal)" '["staging","preview"]'
  assert_equal "$(branches_at shellops stable internal)" '["staging","preview","released"]'
}

@test "the shellops ladder: the staging and public forges" {
  assert_equal "$(promotion_targets_at shellops alpha staging)" "[]"
  assert_equal "$(branches_at shellops beta staging)" '["main"]'
  assert_equal "$(branches_at shellops stable staging)" '["main"]'
  assert_equal "$(promotion_targets_at shellops beta public)" "[]"
  assert_equal "$(branches_at shellops rc public)" '["preview"]'
  assert_equal "$(branches_at shellops stable public)" '["preview","main"]'
}

@test "promotion_targets_at: a site the rung points nothing at is empty" {
  assert_equal "$(promotion_targets_at default rc mirror)" "[]"
}

@test "promotion_targets and promotion_targets_at: a rung the ladder does not climb is refused" {
  run promotion_targets default nightly
  assert_failure
  assert_output --partial "not 'nightly'"

  run promotion_targets_at default nightly internal
  assert_failure
  assert_output --partial "not 'nightly'"
}

@test "promotion_sites: the default ladder's one site, the repository's own forge as origin" {
  assert_equal "$(jq -c . <<< "$(promotion_sites default)")" '{"forge":{"kind":"forges","forges":[{"remote":"origin"}]}}'
}

@test "promotion_sites: the shellops ladder's three sites, each a forges site made of the forges that show it" {
  assert_equal "$(jq -c 'map_values(.kind)' <<< "$(promotion_sites shellops)")" '{"internal":"forges","staging":"forges","public":"forges"}'
  assert_equal "$(jq -c 'map_values([.forges[] | .forge])' <<< "$(promotion_sites shellops)")" '{"internal":["gitlab","forgejo"],"staging":["gitlab","github"],"public":["gitlab","github"]}'
}

@test "promotion_site: one site of a ladder, and null for one it does not declare" {
  assert_equal "$(jq -c '[.forges[] | .forge]' <<< "$(promotion_site shellops staging)")" '["gitlab","github"]'
  assert_equal "$(promotion_site default mirror)" "null"
}

@test "promotion_rung_sites: the sites a rung points at, in the ladder's order, and none for a rung pointing nowhere" {
  assert_equal "$(promotion_rung_sites shellops alpha)" '["internal"]'
  assert_equal "$(promotion_rung_sites shellops beta)" '["internal","staging"]'
  assert_equal "$(promotion_rung_sites shellops stable)" '["internal","staging","public"]'
  assert_equal "$(promotion_rung_sites default dev)" '[]'

  run promotion_rung_sites default nightly
  assert_failure
}

@test "promotion_sites and promotion_site: a ladder no plugin is registered under is refused" {
  run promotion_sites nope
  assert_failure
  assert_output --partial "Unknown promotion: nope"

  run promotion_site nope internal
  assert_failure
}

@test "the default and shellops ladders point every rung at sites they declare" {
  for __ladder in default shellops; do
    __sites="$(@keys "$(promotion_sites "$__ladder")")"
    for __rung in dev alpha beta rc stable; do
      for __site in $(@join "$(@keys "$(promotion_targets "$__ladder" "$__rung")")" ' '); do
        assert_equal "$(@find __site_named "$__sites" "$__site")" "\"$__site\""
      done
    done
  done
}

__site_named() {
  [ "$(@unwrap "$1")" = "$2" ]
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
  assert_equal "$(jq -c '[.internal[] | .branch]' <<< "$(promotion_targets short stable)")" '["preview","released"]'
  assert_equal "$(jq -c '[.[] | .branch]' <<< "$(promotion_targets_at short rc internal)")" '["preview"]'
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

@test "a ladder names its own sites, and its targets are of whatever kind it puts there: a datacenter, not a branch" {
  load_fixture_ladders

  assert_equal "$(jq -c . <<< "$(promotion_targets cloud stable)")" '{"production":[{"kind":"datacenter","datacenter":"fra1","platform":"digitalocean"}]}'
  assert_equal "$(@get "$(promotion_targets_at cloud rc staging)" '.[0].platform')" aws
  assert_equal "$(promotion_targets_at cloud rc production)" "[]"
}

@test "a ladder that declares no sites has none: an empty object, and every site null" {
  load_fixture_ladders

  assert_equal "$(promotion_sites short)" "{}"
  assert_equal "$(promotion_site short internal)" "null"
}

@test "a ladder's site is whatever the ladder puts there: who approves, not a forge list" {
  load_fixture_ladders

  assert_equal "$(jq -c . <<< "$(promotion_sites cloud)")" '{"staging":{"approvers":["sre"]},"production":{"approvers":["sre","cto"]}}'
  assert_equal "$(jq -c . <<< "$(promotion_site cloud production)")" '{"approvers":["sre","cto"]}'
}

@test "promotion_describe: one line per ladder, name then summary" {
  run promotion_describe
  assert_success
  assert_line --partial "default"
  assert_line --partial "dev, alpha, beta, rc, stable"
}

@test "promotion_hop_branch: names the branch a hop to the version is opened from" {
  assert_equal "$(promotion_hop_branch 1.2.0-alpha.1)" "promote/1.2.0-alpha.1"
}

@test "promotion_hop_is_automatic: the hop is the pipeline's at or below the rung the manifest names" {
  rung_is_automatic() {
    case "$1" in
      dev|alpha|beta|rc) printf 'true\n' ;;
      *) printf 'false\n' ;;
    esac
  }

  assert_equal "$(promotion_hop_is_automatic 1.2.0-rc.1)" true
  assert_equal "$(promotion_hop_is_automatic 1.2.0)" false

  run promotion_hop_is_automatic not-a-version
  assert_failure
}
