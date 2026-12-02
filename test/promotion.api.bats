#!/usr/bin/env bats
# Covers lib/promotion/api.sh: the promotion kind, the ladder shellops climbs
# from its own scripts, which sites a
# tag at each rung is put at and which certifications a candidate for it must earn,
# the rung a version sits on, and the kind carrying a ladder of any shape:
# fewer rungs, and sites of another kind than a branch.

setup() {
  load helpers/setup.bash
  source "$SHELLOPS_DIR/lib/promotion/api.sh"
  import "$SHELLOPS_DIR/lib/certification/api.sh"
  promotion__load_ladders "$SHELLOPS_DIR/.scripts"
  certification__load_all "$SHELLOPS_DIR/.scripts"
}

load_fixture_ladders() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$TEST_DIR/fixtures/promotion/cloud.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion__load_ladders "$BATS_TEST_TMPDIR"
}

@test "promotion__names: the project's own ladders, and none from lib" {
  run promotion__names
  assert_success
  assert_equal "$(json_of "$output")" '["shellops"]'
}

@test "every ladder answers the required method, targets" {
  __missing=""
  @join joined "$(promotion__names)" ' '
  for __name in $joined; do
    command -v "$(kinds__fn "$__name" targets)" > /dev/null 2>&1 \
      || __missing="$__missing $__name"
  done
  assert_equal "$__missing" ""
}

@test "the shellops ladder: ADR 000020's table, the branches of origin, the staging copies and the public ones" {
  assert_equal "$(json_of "$(promotion__targets shellops dev)")" "[]"
  assert_equal "$(json_of "$(promotion__targets shellops alpha)")" "[]"
  assert_equal "$(json_of "$(promotion__targets shellops beta)")" '["origin-staging","staging-gitlab-main","staging-github-main"]'
  assert_equal "$(json_of "$(promotion__targets shellops rc)")" '["origin-staging","origin-preview","staging-gitlab-main","staging-github-main","public-gitlab-preview","public-github-preview"]'
  targets="$(promotion__targets shellops stable)"
  count="$(count_at "$targets")"
  assert_equal "$(json_at "$targets" ".[$((count - 4))]")" '"public-github-preview"'
  assert_equal "$(json_at "$targets" ".[$((count - 3))]")" '"public-github-main"'
  assert_equal "$(json_at "$targets" ".[$((count - 2))]")" '"public-gitlab-release"'
  assert_equal "$(json_at "$targets" ".[$((count - 1))]")" '"public-github-release"'
  @len first "$(promotion__targets shellops stable)"
  assert_equal "$first" 11
}

@test "the shellops ladder: a stable tag gets a release on each public copy, and on no other" {
  sites="$(promotion__sites shellops)"
  assert_equal "$(shaped "$sites" kind '."public-gitlab-release".kind' forge '."public-gitlab-release".repository.forge' repo '."public-gitlab-release".repository.repo')" '{"kind":"release","forge":"gitlab","repo":"shellops"}'
  assert_equal "$(shaped "$sites" kind '."public-github-release".kind' forge '."public-github-release".repository.forge' repo '."public-github-release".repository.repo')" '{"kind":"release","forge":"github","repo":"shellops"}'
}

@test "promotion__certifies: on the shellops ladder no rung asks for a certification while the proofs are rebuilt, and a rung it does not climb is refused" {
  for __rung in dev alpha beta rc stable; do
    assert_equal "$(json_of "$(promotion__certifies shellops "$__rung")")" "[]"
  done
  run promotion__certifies shellops gamma
  assert_failure
}

@test "promotion__certifies: a ladder that leaves the method out needs no certification, and a rung it does not climb is refused" {
  load_fixture_ladders

  assert_equal "$(json_of "$(promotion__certifies short rc)")" "[]"

  run promotion__certifies short beta
  assert_failure
  assert_output --partial "not 'beta'"
}

@test "promotion__targets: a rung the ladder does not climb is refused" {
  run promotion__targets shellops nightly
  assert_failure
  assert_output --partial "not 'nightly'"
}

@test "promotion__sites: the shellops ladder has nine branches of its copies, each knowing its forge, and a release on each public copy" {
  sites="$(promotion__sites shellops)"
  assert_equal "$(shaped "$sites" origin-staging '."origin-staging".repository.forge' origin-preview '."origin-preview".repository.forge' origin-released '."origin-released".repository.forge' staging-gitlab-main '."staging-gitlab-main".repository.forge' staging-github-main '."staging-github-main".repository.forge' public-gitlab-preview '."public-gitlab-preview".repository.forge' public-gitlab-main '."public-gitlab-main".repository.forge' public-github-preview '."public-github-preview".repository.forge' public-github-main '."public-github-main".repository.forge')" \
    '{"origin-staging":"gitlab","origin-preview":"gitlab","origin-released":"gitlab","staging-gitlab-main":"gitlab","staging-github-main":"github","public-gitlab-preview":"gitlab","public-gitlab-main":"gitlab","public-github-preview":"github","public-github-main":"github"}'
  assert_equal "$(shaped "$sites" public-gitlab-release '."public-gitlab-release".kind' public-github-release '."public-github-release".kind')" \
    '{"public-gitlab-release":"release","public-github-release":"release"}'
  assert_equal "$(text_at "$sites" '."public-github-release".repository.forge')" github
  assert_equal "$(count_at "$sites")" 11
  assert_equal "$(text_at "$(promotion__sites shellops)" '."staging-github-main".repository.host')" https://github.com
}

@test "promotion__site: a site as the ladder wrote it, and null for one it does not declare" {
  assert_equal "$(json_of "$(promotion__site shellops origin-staging)")" '{"kind":"branch","branch":"staging","repository":{"kind":"worktree","remote":"origin","forge":"gitlab"}}'
  assert_equal "$(text_at "$(promotion__site shellops staging-github-main)" .repository.host)" https://github.com
  assert_equal "$(promotion__site shellops mirror)" "null"
}

@test "promotion__sites and promotion__site: a ladder no plugin is registered under is refused" {
  run promotion__sites nope
  assert_failure
  assert_output --partial "Unknown promotion: nope"

  run promotion__site nope staging
  assert_failure
}

@test "the shellops ladder puts every rung at sites it declares, and names certifications there are" {
  __certifications="$(certification__names)"
  @keys __sites "$(promotion__sites shellops)"
  for __rung in dev alpha beta rc stable; do
    @join joined "$(promotion__targets shellops "$__rung")" ' '
    for __site in $joined; do
      @find found __named "$__sites" "$__site"
      assert_equal "$found" "\"$__site\""
    done
    @join joined "$(promotion__certifies shellops "$__rung")" ' '
    for __certification in $joined; do
      @find found __named "$__certifications" "$__certification"
      assert_equal "$found" "\"$__certification\""
    done
  done
}

__named() {
  @unwrap __named__text "$1"
  [ "$__named__text" = "$2" ]
}

@test "promotion__rung_of_version: a prerelease sits on its channel, a clean version on stable" {
  assert_equal "$(promotion__rung_of_version 1.2.0-beta.1)" beta
  assert_equal "$(promotion__rung_of_version 1.2.0)" stable
}

@test "promotion__load_ladders: a ladder from another root loads and is its own" {
  load_fixture_ladders

  run kinds__registered promotion short
  assert_output true
  assert_equal "$(json_of "$(promotion__targets short stable)")" '["preview","released"]'
  assert_equal "$(json_of "$(promotion__targets short rc)")" '["preview"]'
  assert_equal "$(json_of "$(promotion__targets short dev)")" "[]"
}

@test "a ladder climbs the rungs it answers: fewer than shellops, and a rung it lacks is refused by name" {
  load_fixture_ladders

  run promotion__targets short beta
  assert_failure
  assert_output --partial "The short ladder climbs dev, rc and stable, not 'beta'."

  run promotion__targets cloud dev
  assert_failure
  assert_output --partial "The cloud ladder climbs rc and stable, not 'dev'."
}

@test "a ladder's sites are whatever the ladder puts there: a datacenter with its approvers, naming no kind" {
  load_fixture_ladders

  assert_equal "$(json_of "$(promotion__targets cloud stable)")" '["production"]'
  assert_equal "$(json_of "$(promotion__site cloud production)")" '{"approvers":["sre","cto"],"datacenter":"fra1","platform":"digitalocean"}'
  assert_equal "$(text_at "$(promotion__site cloud staging)" .platform)" aws
}

@test "a site carries its repository as a struct, and the kind reads nothing into it" {
  load_fixture_ladders

  assert_equal "$(json_of "$(promotion__site short preview)")" '{"kind":"branch","branch":"preview","repository":{"kind":"worktree","remote":"origin"}}'
  assert_equal "$(promotion__site short internal)" "null"
}

@test "promotion__describe: one line per ladder, name then summary" {
  run promotion__describe
  assert_success
  assert_line --partial "shellops"
  assert_line --partial "dev, alpha, beta, rc, stable"
}

@test "promotion__review__branch: names the branch the promotion to the version is opened from" {
  assert_equal "$(promotion__review__branch 1.2.0-alpha.1)" "promote/1.2.0-alpha.1"
}

@test "promotion__review__is_promotion: true on a promotion branch, with a label that plans a version and no changed file" {
  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","changed_files":0,"labels":[{"name":"release/stable"}]}'
  assert_output "true"

  run printing promotion__review__is_promotion '{"head":"promote/1.2.0-alpha.1","changed_files":0,"labels":[{"name":"hat/unknown"},{"name":"release/promote"}]}'
  assert_output "true"
}

@test "promotion__review__is_promotion: reads the branch as GitHub and Forgejo give it" {
  run printing promotion__review__is_promotion '{"head":{"ref":"promote/1.2.0"},"changed_files":0,"labels":[{"name":"release/stable"}]}'
  assert_output "true"
}

@test "promotion__review__is_promotion: false without the branch, and without the label" {
  run printing promotion__review__is_promotion '{"head":"fix/a-bug","changed_files":0,"labels":[{"name":"release/stable"}]}'
  assert_output "false"

  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","changed_files":0,"labels":[{"name":"type/fix"}]}'
  assert_output "false"

  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","changed_files":0}'
  assert_output "false"
}

@test "promotion__review__is_promotion: false when the forge counts a changed file, and when it gives no count" {
  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","changed_files":2,"labels":[{"name":"release/stable"}]}'
  assert_output "false"

  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","changed_files":null,"labels":[{"name":"release/stable"}]}'
  assert_output "false"

  run printing promotion__review__is_promotion '{"head":"promote/1.2.0","labels":[{"name":"release/stable"}]}'
  assert_output "false"
}

@test "promotion__hop_is_automatic: the hop is the pipeline's at or below the rung the manifest names" {
  bump__rung_is_automatic() {
    case "$1" in
      dev|alpha|beta|rc) printf 'true\n' ;;
      *) printf 'false\n' ;;
    esac
  }

  assert_equal "$(promotion__hop_is_automatic 1.2.0-rc.1)" true
  assert_equal "$(promotion__hop_is_automatic 1.2.0)" false
}
