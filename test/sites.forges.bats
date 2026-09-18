#!/usr/bin/env bats
# Covers the forges site (lib/sites/forges.sh, reached through
# lib/sites/api.sh): the forges a site carries and what each says, the clone
# readied for one, a candidate staged on the forges with a host and proven
# by their runs, and a tag reaching every forge with the rung's targets
# following it. The git primitives, the target kind's reach and the
# report-run action are recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/sites/api.sh"

  GIT="$BATS_TEST_TMPDIR/git"
  REACHES="$BATS_TEST_TMPDIR/reaches"
  REPORTS="$BATS_TEST_TMPDIR/reports"
  : > "$GIT"; : > "$REACHES"; : > "$REPORTS"
  git_remote_set() { printf 'remote %s %s\n' "$1" "$2" >> "$GIT"; }
  git_authorize_host() { printf 'authorize %s %s %s\n' "$1" "$2" "$3" >> "$GIT"; }
  git_push_tag() { printf 'tag %s %s\n' "$1" "$2" >> "$GIT"; }
  targets_reach() { printf '%s %s %s %s\n' "$(@get "$1" '.kind')" "$(@get "$1" '.remote' origin)" "$(@get "$1" '.branch')" "$2" >> "$REACHES"; }
  OUTCOMES="$(@obj)"
  __sites__forges__report() {
    printf '%s %s %s %s %s %s %s\n' \
      "$1" "$(@get "$2" '.forge')" "$3" \
      "$(@get "$2" '.owner')" "$(@get "$2" '.repo')" "$(@get "$2" '.host')" "$(@get "$2" '.token_env')" >> "$REPORTS"
    __outcome="$(@get "$OUTCOMES" ".$(@get "$2" '.forge')" '')"
    [ -n "$__outcome" ] || return 1
    printf '%s\n' "$__outcome"
  }

  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
}

gitlab_com() {
  @obj '.forge' gitlab '.remote' staging-gitlab '.host' https://gitlab.com '.owner' creature-workshop/staging '.repo' shellops '.user' oauth2 '.token_env' GITLAB_PROMOTION_TOKEN
}

github() {
  @obj '.forge' github '.remote' staging-github '.host' https://github.com '.owner' creature-workshop '.repo' shellops-staging '.user' x-access-token '.token_env' GITHUB_PROMOTION_TOKEN
}

# A site of two forges on the public hosts.
staging_site() {
  @obj '.kind' forges '.forges' "$(@arr "$(gitlab_com)" "$(github)")"
}

# A site of origin and a forge it mirrors to.
internal_site() {
  @obj '.kind' forges '.forges' "$(@arr "$(@obj '.forge' gitlab '.remote' origin)" "$(@obj '.forge' forgejo '.mirrored' "$(@true)")")"
}

main_target() {
  @arr "$(@obj '.kind' forge-branch '.branch' main)"
}

green() {
  OUTCOMES="$(@obj '.gitlab' '{"state":"success","url":"https://gl/1"}' '.github' '{"state":"success","url":"https://gh/1"}')"
}

@test "the forges site is registered, and answers its summary" {
  run kinds_registered site forges
  assert_output true
  run sites_summary forges
  assert_output --partial "A set of forges"
}

@test "forges: a site's forges in the ladder's order, and none for a site declaring none" {
  assert_equal "$(jq -c '[.[] | .forge]' <<< "$(__sites__forges__forges "$(internal_site)")")" '["gitlab","forgejo"]'
  assert_equal "$(__sites__forges__forges "$(@obj '.kind' forges)")" "[]"
}

@test "pushed_to: every forge but a mirrored one" {
  assert_equal "$(__sites__forges__pushed_to "$(@obj '.remote' origin)")" true
  assert_equal "$(__sites__forges__pushed_to "$(@obj '.forge' forgejo '.mirrored' "$(@true)")")" false
}

@test "candidate_branch: candidate, unless the forge names another" {
  assert_equal "$(__sites__forges__candidate_branch "$(@obj '.remote' origin)")" candidate
  assert_equal "$(__sites__forges__candidate_branch "$(@obj '.remote' elsewhere '.candidate' next)")" next
}

@test "name: the adaptor's name, or the remote for a forge naming none" {
  assert_equal "$(__sites__forges__name "$(github)")" github
  assert_equal "$(__sites__forges__name "$(@obj '.remote' origin)")" origin
}

@test "remote: a forge naming only a remote is reached as it is, and the clone is left alone" {
  run __sites__forges__remote "$(@obj '.remote' origin)"
  assert_success
  assert_output origin
  assert_equal "$(cat "$GIT")" ""
}

@test "remote: a forge naming a host has its remote pointed at the repository there and the host authorized with its token" {
  export GITHUB_PROMOTION_TOKEN=ghp-secret

  run __sites__forges__remote "$(github)"
  assert_success
  assert_output staging-github
  assert_equal "$(cat "$GIT")" "remote staging-github https://github.com/creature-workshop/shellops-staging.git
authorize https://github.com x-access-token ghp-secret"
}

@test "remote: a subgroup's path is the owner" {
  run __sites__forges__remote "$(gitlab_com)"
  assert_success
  assert_equal "$(head -n1 "$GIT")" "remote staging-gitlab https://gitlab.com/creature-workshop/staging/shellops.git"
}

@test "remote: a forge naming no remote is refused" {
  run __sites__forges__remote "$(@obj '.forge' github '.host' https://github.com)"
  assert_failure
  assert_output --partial "a forge names the remote this clone reaches it by, and this one does not"
}

@test "remote: a forge with a host whose token variable is unset is refused, naming the variable" {
  unset GITHUB_PROMOTION_TOKEN

  run __sites__forges__remote "$(github)"
  assert_failure
  assert_output --partial "GITHUB_PROMOTION_TOKEN is unset; cannot push to github."
  assert_equal "$(cat "$GIT")" ""
}

@test "remote: a forge with a host naming no token variable is refused" {
  run __sites__forges__remote "$(@obj '.forge' github '.remote' r '.host' https://github.com '.owner' o '.repo' r)"
  assert_failure
  assert_output --partial "names the variable its token is in, and this one does not"
}

@test "stage: pushes the candidate to each forge with a host, on that forge's remote" {
  run sites_stage staging "$(staging_site)" abc123
  assert_success
  assert_output --partial "Pushing abc123 to candidate on gitlab (staging-gitlab), at the staging deployment site."
  assert_equal "$(cat "$REACHES")" "forge-branch staging-gitlab candidate abc123
forge-branch staging-github candidate abc123"
}

@test "stage: a site whose forges have no host stages nothing" {
  run sites_stage internal "$(internal_site)" abc123
  assert_success
  assert_output --partial "Nothing to stage at internal: no forge there has a host."
  assert_equal "$(cat "$REACHES")" ""
}

@test "stage: a refused push stops the pushes after it" {
  targets_reach() { printf '%s\n' "$(@get "$1" '.remote')" >> "$REACHES"; return 1; }

  run sites_stage staging "$(staging_site)" abc123
  assert_failure
  assert_equal "$(cat "$REACHES")" "staging-gitlab"
}

@test "prove: waits for each forge with a host and answers one verdict per forge, named for the site" {
  green

  run --separate-stderr sites_prove staging "$(staging_site)" abc123
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '[{"name":"gitlab","state":"success","url":"https://gl/1"},{"name":"github","state":"success","url":"https://gh/1"}]'
  assert_equal "$(cat "$REPORTS")" "staging gitlab abc123 creature-workshop/staging shellops https://gitlab.com GITLAB_PROMOTION_TOKEN
staging github abc123 creature-workshop shellops-staging https://github.com GITHUB_PROMOTION_TOKEN"
}

@test "prove: a run that could not be waited for is unanswered, and the other forges are still asked" {
  OUTCOMES="$(@obj '.github' '{"state":"failure","url":"https://gh/9"}')"

  run --separate-stderr sites_prove staging "$(staging_site)" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | .state]' <<< "$output")" '["unanswered","failure"]'
  assert_equal "$(wc -l < "$REPORTS")" "2"
}

@test "prove: a mirrored forge is asked for its own run, and the forge this clone came from is not" {
  OUTCOMES="$(@obj '.forgejo' '{"state":"success","url":"https://fj/7"}')"

  run --separate-stderr sites_prove internal "$(internal_site)" abc123
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '[{"name":"forgejo","state":"success","url":"https://fj/7"}]'
  assert_equal "$(cat "$REPORTS")" "internal forgejo abc123 null null null null"
}

@test "prove: on a run at the mirrored forge, that forge is the run and the other is asked" {
  export SHELLOPS_FORGE=forgejo
  OUTCOMES="$(@obj '.gitlab' '{"state":"success","url":"https://gl/3"}')"

  run --separate-stderr sites_prove internal "$(internal_site)" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | .name]' <<< "$output")" '["gitlab"]'
}

@test "prove: a site of the origin forge alone has no verdicts" {
  run --separate-stderr sites_prove internal "$(@obj '.kind' forges '.forges' "$(@arr "$(@obj '.forge' gitlab '.remote' origin)")")" abc123
  assert_success
  assert_equal "$output" "[]"
  assert_equal "$(cat "$REPORTS")" ""
}

# Puts the real report back in place of the recorder, and records the flags
# it hands the action instead.
real_report() {
  . "$SHELLOPS_DIR/lib/sites/forges.sh"
  __sites__forges__report_run() {
    printf '%s\n' "$*" >> "$REPORTS"
    printf '{"state":"success","url":"https://run/1"}\n'
  }
}

@test "__sites__forges__report: a forge with a host hands the action its owner, repo, host and token variable" {
  real_report
  run __sites__forges__report staging "$(gitlab_com)" abc123
  assert_success
  assert_output '{"state":"success","url":"https://run/1"}'
  assert_equal "$(cat "$REPORTS")" "--site staging --forge gitlab --sha abc123 --owner creature-workshop/staging --repo shellops --host https://gitlab.com --token-env GITLAB_PROMOTION_TOKEN"
}

@test "__sites__forges__report: a mirrored forge naming no host hands the action no owner, repo, host or token flag" {
  real_report
  run __sites__forges__report internal "$(@obj '.forge' forgejo '.mirrored' "$(@true)")" abc123
  assert_success
  assert_equal "$(cat "$REPORTS")" "--site internal --forge forgejo --sha abc123"
}

@test "reach: pushes the tag to each forge, then the targets on that forge's remote" {
  run sites_reach staging "$(staging_site)" 1.2.0-beta.1 abc123 "$(main_target)"
  assert_success
  assert_equal "$(grep '^tag' "$GIT")" "tag staging-gitlab 1.2.0-beta.1
tag staging-github 1.2.0-beta.1"
  assert_equal "$(cat "$REACHES")" "forge-branch staging-gitlab main abc123
forge-branch staging-github main abc123"
}

@test "reach: a mirrored forge is left alone, and origin needs no readying" {
  run sites_reach internal "$(internal_site)" 1.2.0-rc.1 abc123 "$(main_target)"
  assert_success
  assert_output --partial "forgejo is mirrored"
  assert_equal "$(cat "$GIT")" "tag origin 1.2.0-rc.1"
  assert_equal "$(cat "$REACHES")" "forge-branch origin main abc123"
}

@test "reach: a forge that refuses the tag stops the forges after it, and no target there is reached" {
  git_push_tag() { printf 'tag %s %s\n' "$1" "$2" >> "$GIT"; [ "$1" != staging-gitlab ]; }

  run sites_reach staging "$(staging_site)" 1.2.0-beta.1 abc123 "$(main_target)"
  assert_failure
  assert_output --partial "gitlab (staging-gitlab) refused the tag 1.2.0-beta.1."
  assert_equal "$(cat "$REACHES")" ""
}
