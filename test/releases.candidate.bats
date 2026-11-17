#!/usr/bin/env bats
# Covers lib/releases/candidate.sh: a commit proven as a version's candidate
# through the certifications the ladder names for its rung, shellops' own
# certifications on a ladder fixture that asks for them: put at the
# candidate branch of each repository the certification names that has a
# host, each repository's pipeline waited for and recorded through
# report-run, green everywhere before the tag may follow and red anywhere
# named; and the promotions with nothing to prove, a stable one, a rung that
# needs no certification, shellops' own ladder while its proofs are
# rebuilt, no ladder, and no version at all. The git primitives and the
# report-run action are recorded rather than run.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/candidate.sh"
  cp "$TEST_DIR/fixtures/promotion/proving.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion__load_ladders "$SHELLOPS_DIR/.scripts"
  promotion__load_ladders "$BATS_TEST_TMPDIR"
  certification__load_all "$SHELLOPS_DIR/.scripts"

  REACHES="$BATS_TEST_TMPDIR/reaches"
  REPORTS="$BATS_TEST_TMPDIR/reports"
  : > "$REACHES"
  : > "$REPORTS"
  git__force_move_branch() { printf '%s %s %s\n' "$1" "$2" "$4" >> "$REACHES"; }
  git__remote_branch_tip() { :; }
  git__commit_of() { printf '%s\n' "$1"; }
  git__remote_set() { :; }
  git__authorize_host() { :; }
  @obj OUTCOMES
  __pipelines__report() {
    @get __setup__forge "$2" '.forge'
    @get __setup__owner "$2" '.owner'
    @get __setup__repo "$2" '.repo'
    @get __setup__host "$2" '.host'
    @get __setup__token_env "$2" '.token_env'
    printf '%s %s %s %s %s %s %s\n' \
      "$1" "$__setup__forge" "$3" \
      "$__setup__owner" "$__setup__repo" "$__setup__host" "$__setup__token_env" >> "$REPORTS"
    @get __outcome "$OUTCOMES" ".\"${1}\"" ''
    [ -n "$__outcome" ] || return 1
    printf '%s\n' "$__outcome"
  }
  LADDER=proving
  manifest__get() { case "$1" in promotion) echo "$LADDER" ;; esac; }

  export SHELLOPS_FORGE=gitlab
  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
}

# Every repository named answers green.
all_green() {
  @obj OUTCOMES
  for __name in "$@"; do
    @set OUTCOMES "$OUTCOMES" ".\"$__name\"" '{"state":"success","url":"https://run/'"$__name"'"}'
  done
}

load_short_ladder() {
  cp "$TEST_DIR/fixtures/promotion/short.promotion.op.sh" "$BATS_TEST_TMPDIR/"
  promotion__load_ladders "$BATS_TEST_TMPDIR"
  LADDER=short
}

@test "releases__release_candidate: on shellops' own ladder no rung has anything to prove while the proofs are rebuilt, and nothing is pushed or waited for" {
  LADDER=shellops

  for __version in 1.2.0-alpha.1 1.2.0-beta.1 1.2.0-rc.1; do
    run releases__release_candidate abc123 "$__version"
    assert_success
    assert_output --partial "Nothing to prove"
  done
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$REPORTS")" ""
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

@test "releases__release_candidate: an alpha is proven by the mirror's own run, with nothing staged" {
  all_green mirror

  run releases__release_candidate abc123 1.2.0-alpha.1
  assert_success
  assert_output --partial "Nothing to stage at origin"
  assert_output --partial "Nothing to stage at mirror"
  assert_output --partial "Every check on abc123 is green"
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$REPORTS")" "mirror forgejo abc123 null null null null"
}

@test "releases__release_candidate: a rung the ladder names no certification for has nothing to prove" {
  load_short_ladder

  run releases__release_candidate abc123 1.2.0-rc.1
  assert_success
  assert_output --partial "Nothing to prove: the rc rung needs no certification."
  assert_equal "$(cat "$REACHES")" ""
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: a project that declares no ladder has nothing to prove" {
  LADDER=""

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_output --partial "Nothing to prove: no ladder is declared."
  assert_equal "$(cat "$REACHES")" ""
}

@test "releases__release_candidate: a beta candidate is put at both staging copies, then each pipeline waited for and recorded for its repository" {
  all_green mirror staging-gitlab staging-github

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_output --partial "Proving abc123 as the candidate for 1.2.0-beta.1: beta."
  assert_output --partial "Every check on abc123 is green; 1.2.0-beta.1 may be tagged."
  assert_equal "$(cat "$REACHES")" "staging-gitlab candidate abc123
staging-github candidate abc123"
  assert_equal "$(cat "$REPORTS")" "mirror forgejo abc123 null null null null
staging-gitlab gitlab abc123 creature-workshop/staging shellops https://gitlab.com GITLAB_PROMOTION_TOKEN
staging-github github abc123 creature-workshop shellops-staging https://github.com GITHUB_PROMOTION_TOKEN"
}

@test "releases__release_candidate: every push lands before any pipeline is waited for" {
  all_green mirror staging-gitlab staging-github
  __pipelines__report() { cat "$REACHES" >> "$REPORTS"; printf '{"state":"success","url":""}\n'; }

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_success
  assert_equal "$(head -n2 "$REPORTS")" "staging-gitlab candidate abc123
staging-github candidate abc123"
}

@test "releases__release_candidate: an rc candidate adds the public copies" {
  all_green mirror staging-gitlab staging-github public-gitlab public-github

  run releases__release_candidate abc123 1.2.0-rc.1
  assert_success
  assert_equal "$(cut -d' ' -f1,2 "$REPORTS")" "mirror forgejo
staging-gitlab gitlab
staging-github github
public-gitlab gitlab
public-github github"
}

@test "releases__release_candidate: a red pipeline anywhere is refused, naming each red repository, after every pipeline was waited for" {
  all_green mirror staging-gitlab staging-github public-gitlab public-github
  @set OUTCOMES "$OUTCOMES" '."staging-github"' '{"state":"failure","url":"https://run/9"}'
  @set OUTCOMES "$OUTCOMES" '."public-gitlab"' '{"state":"none","url":""}'

  run releases__release_candidate abc123 1.2.0-rc.1
  assert_failure
  assert_output --partial "abc123 is not proven as the candidate for 1.2.0-rc.1; red: staging-github failure https://run/9; public-gitlab none ."
  assert_equal "$(wc -l < "$REPORTS")" "5"
}

@test "releases__release_candidate: a pipeline that could not be waited for is unanswered, and so not green" {
  all_green mirror staging-gitlab

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "red: staging-github unanswered"
}

@test "releases__release_candidate: a refused push stops the pushes after it, and nothing is waited for" {
  all_green mirror staging-gitlab staging-github
  git__force_move_branch() { printf '%s\n' "$1" >> "$REACHES"; return 1; }

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_equal "$(cat "$REACHES")" "staging-gitlab"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: a repository whose token is unset is refused before anything is pushed there" {
  unset GITHUB_PROMOTION_TOKEN

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "GITHUB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$REACHES")" "staging-gitlab candidate abc123"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "releases__release_candidate: a version on a rung the ladder does not climb is refused" {
  load_short_ladder

  run releases__release_candidate abc123 1.2.0-beta.1
  assert_failure
  assert_output --partial "not 'beta'"
}
