#!/usr/bin/env bats
# Covers lib/releases/candidate.sh: a commit proven as a version's candidate
# at the deployment sites its rung reaches, through the forges site: staged
# on each forge with a host, each forge's run waited for and recorded through
# report-run, green everywhere before the tag may follow and red anywhere
# named; and the promotions with nothing to prove, a stable one, a rung that
# runs nothing anywhere, and no version at all. The target kind's reach, the
# git primitives and the report-run action are recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/candidate.sh"
  promotion__load_ladders "$SHELLOPS_DIR/.scripts"

  REACHES="$BATS_TEST_TMPDIR/reaches"
  REPORTS="$BATS_TEST_TMPDIR/reports"
  : > "$REACHES"
  : > "$REPORTS"
  targets__reach() { printf '%s %s %s %s\n' "$(@get "$1" '.kind')" "$(@get "$1" '.remote')" "$(@get "$1" '.branch')" "$2" >> "$REACHES"; }
  git__remote_set() { :; }
  git__authorize_host() { :; }
  OUTCOMES="$(@obj)"
  __sites__forges__report() {
    printf '%s %s %s %s %s %s %s\n' \
      "$1" "$(@get "$2" '.forge')" "$3" \
      "$(@get "$2" '.owner')" "$(@get "$2" '.repo')" "$(@get "$2" '.host')" "$(@get "$2" '.token_env')" >> "$REPORTS"
    __outcome="$(@get "$OUTCOMES" ".${1}_$(@get "$2" '.forge')" '')"
    [ -n "$__outcome" ] || return 1
    printf '%s\n' "$__outcome"
  }
  LADDER=shellops
  manifest__get() { case "$1" in promotion) echo "$LADDER" ;; esac; }

  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
}

# Every forge at the sites named answers green.
all_green() {
  OUTCOMES="$(@obj)"
  for __pair in "$@"; do
    OUTCOMES="$(@set "$OUTCOMES" ".$__pair" '{"state":"success","url":"https://run/'"$__pair"'"}')"
  done
}

load_short_ladder() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion__load_ladders "$BATS_TEST_TMPDIR"
  LADDER=short
}

@test "releases__release_candidate: no version planned is nothing to prove" {
  run releases__release_candidate abc123 ""
  assert_success
  assert_output --partial "No version is planned, so there is no candidate to prove."
  assert_equal "$(cat "$REACHES")" ""
}

@test "releases__release_candidate: a stable promotion runs no candidate" {
  run releases__release_candidate abc123 1.2.0
  assert_success
  assert_output --partial "A stable version is never a candidate"
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: an alpha is proven by the mirror's own run at internal, with nothing staged" {
  all_green internal_forgejo

  run releases__release_candidate abc123 1.2.0-alpha.1
  assert_success
  assert_output --partial "Nothing to stage at internal"
  assert_output --partial "Every deployment site ran abc123 green"
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$REPORTS")" "internal forgejo abc123 null null null null"
}

@test "releases__release_candidate: a version whose rung reaches no site has nothing to prove" {
  LADDER=default

  run releases__release_candidate abc123 1.2.0-alpha.1
  assert_success
  assert_output --partial "Nothing to prove: the alpha rung reaches no deployment site that proves a candidate."
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: on the default ladder no rung runs the candidate anywhere" {
  LADDER=default

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_output --partial "No deployment site ran abc123"
  assert_equal "$(cat "$REACHES")" ""
}

@test "releases__release_candidate: a beta candidate is pushed to both staging forges, then each run waited for and recorded for its site" {
  all_green internal_forgejo staging_gitlab staging_github

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_output --partial "Proving abc123 as the candidate for 1.2.0-beta.1 at 2 deployment site(s)."
  assert_output --partial "Every deployment site ran abc123 green; 1.2.0-beta.1 may be tagged."
  assert_equal "$(cat "$REACHES")" "forge-branch staging-gitlab candidate abc123
forge-branch staging-github candidate abc123"
  assert_equal "$(cat "$REPORTS")" "internal forgejo abc123 null null null null
staging gitlab abc123 creature-workshop/staging shellops https://gitlab.com GITLAB_PROMOTION_TOKEN
staging github abc123 creature-workshop shellops-staging https://github.com GITHUB_PROMOTION_TOKEN"
}

@test "releases__release_candidate: every push lands before any run is waited for" {
  all_green internal_forgejo staging_gitlab staging_github
  __sites__forges__report() { cat "$REACHES" >> "$REPORTS"; printf '{"state":"success","url":""}\n'; }

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_equal "$(head -n2 "$REPORTS")" "forge-branch staging-gitlab candidate abc123
forge-branch staging-github candidate abc123"
}

@test "releases__release_candidate: an rc candidate adds the public duo" {
  all_green internal_forgejo staging_gitlab staging_github public_gitlab public_github

  run releases__release_candidate abc123 1.2.0-rc.1
  assert_success
  assert_equal "$(cut -d' ' -f1,2 "$REPORTS")" "internal forgejo
staging gitlab
staging github
public gitlab
public github"
}

@test "releases__release_candidate: a red run anywhere is refused, naming each red forge, after every run was waited for" {
  all_green internal_forgejo staging_gitlab staging_github public_gitlab public_github
  OUTCOMES="$(@set "$OUTCOMES" '.staging_github' '{"state":"failure","url":"https://run/9"}')"
  OUTCOMES="$(@set "$OUTCOMES" '.public_gitlab' '{"state":"none","url":""}')"

  run releases__release_candidate abc123 1.2.0-rc.1
  assert_failure
  assert_output --partial "abc123 is not proven as the candidate for 1.2.0-rc.1; red: staging/github failure https://run/9; public/gitlab none ."
  assert_equal "$(wc -l < "$REPORTS")" "5"
}

@test "releases__release_candidate: a run that could not be waited for is unanswered, and so not green" {
  all_green internal_forgejo staging_gitlab

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "red: staging/github unanswered"
}

@test "releases__release_candidate: a refused push stops the pushes after it, and nothing is waited for" {
  all_green internal_forgejo staging_gitlab staging_github
  targets__reach() { printf '%s\n' "$(@get "$1" '.remote')" >> "$REACHES"; return 1; }

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_equal "$(cat "$REACHES")" "staging-gitlab"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: a forge whose token is unset is refused before anything is pushed" {
  unset GITHUB_PROMOTION_TOKEN

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "GITHUB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$REACHES")" "forge-branch staging-gitlab candidate abc123"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: a version on a rung the ladder does not climb is refused" {
  load_short_ladder

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "not 'beta'"
}
