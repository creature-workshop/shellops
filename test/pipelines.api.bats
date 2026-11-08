#!/usr/bin/env bats
# Covers lib/pipelines/api.sh: a commit put at the candidate branch of each
# repository with a host, the pipeline of every repository but the one this
# run is on waited for, a repository on no forge neither pushed to nor
# waited for, and the verdicts across repositories with every push landing
# before any pipeline is waited for. The git primitives and the report-run
# action are recorded rather than run.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/pipelines/api.sh"

  REACHES="$BATS_TEST_TMPDIR/reaches"
  REPORTS="$BATS_TEST_TMPDIR/reports"
  : > "$REACHES"; : > "$REPORTS"
  git__remote_set() { :; }
  git__authorize_host() { :; }
  git__remote_branch_tip() { :; }
  git__commit_of() { printf '%s\n' "$1"; }
  git__force_move_branch() { printf '%s %s %s\n' "$1" "$2" "$4" >> "$REACHES"; }
  OUTCOMES="$(@obj)"
  __pipelines__report() {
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
  @obj '.kind' worktree '.forge' gitlab '.remote' staging-gitlab '.host' https://gitlab.com '.owner' creature-workshop/staging '.repo' shellops '.user' oauth2 '.token_env' GITLAB_PROMOTION_TOKEN
}

github() {
  @obj '.kind' worktree '.forge' github '.remote' staging-github '.host' https://github.com '.owner' creature-workshop '.repo' shellops-staging '.user' x-access-token '.token_env' GITHUB_PROMOTION_TOKEN
}

origin() {
  @obj '.kind' worktree '.remote' origin '.forge' gitlab
}

mirror() {
  @obj '.kind' worktree '.forge' forgejo '.mirrored' "$(@true)"
}

# A repository git alone reaches, on no forge.
plain() {
  @obj '.kind' worktree '.remote' plain
}

# The repository <repository> under the name <name>, as the ladder hands it over.
named() {
  @obj '.name' "$1" '.repository' "$2"
}

# The two staging copies on the public hosts.
staging() {
  @arr "$(named staging-gitlab "$(gitlab_com)")" "$(named staging-github "$(github)")"
}

# The box's GitLab and the Forgejo it mirrors to.
internal() {
  @arr "$(named origin "$(origin)")" "$(named mirror "$(mirror)")"
}

green() {
  OUTCOMES="$(@obj '.gitlab' '{"state":"success","url":"https://gl/1"}' '.github' '{"state":"success","url":"https://gh/1"}' '.forgejo' '{"state":"success","url":"https://fj/7"}')"
}

@test "stage: puts the candidate at the candidate branch of each repository with a host" {
  run __pipelines__stage_all "$(staging)" abc123
  assert_success
  assert_output --partial "Pushing abc123 to candidate on gitlab (staging-gitlab), for staging-gitlab."
  assert_equal "$(cat "$REACHES")" "staging-gitlab candidate abc123
staging-github candidate abc123"
}

@test "stage: a repository without a host is left alone, this run's forge and a mirror alike" {
  run __pipelines__stage_all "$(internal)" abc123
  assert_success
  assert_output --partial "Nothing to stage at origin"
  assert_output --partial "Nothing to stage at mirror"
  assert_equal "$(cat "$REACHES")" ""
}

@test "stage: a repository on no forge is left alone, and says so" {
  run __pipelines__stage_all "$(@arr "$(named plain "$(plain)")")" abc123
  assert_success
  assert_output --partial "Nothing to stage at plain: it lives on no forge"
  assert_equal "$(cat "$REACHES")" ""
}

@test "stage: a refused push stops the pushes after it" {
  git__force_move_branch() { printf '%s\n' "$1" >> "$REACHES"; return 1; }

  run __pipelines__stage_all "$(staging)" abc123
  assert_failure
  assert_equal "$(cat "$REACHES")" "staging-gitlab"
}

@test "stage: a repository whose token is unset is refused before anything is pushed there" {
  unset GITHUB_PROMOTION_TOKEN

  run __pipelines__stage_all "$(staging)" abc123
  assert_failure
  assert_output --partial "GITHUB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$REACHES")" "staging-gitlab candidate abc123"
}

@test "verdicts: each repository but the one this run is on answers one, named for the repository" {
  green

  run --separate-stderr __pipelines__verdicts "$(staging)" abc123
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '[{"repository":"staging-gitlab","forge":"gitlab","state":"success","url":"https://gl/1"},{"repository":"staging-github","forge":"github","state":"success","url":"https://gh/1"}]'
  assert_equal "$(cat "$REPORTS")" "staging-gitlab gitlab abc123 creature-workshop/staging shellops https://gitlab.com GITLAB_PROMOTION_TOKEN
staging-github github abc123 creature-workshop shellops-staging https://github.com GITHUB_PROMOTION_TOKEN"
}

@test "verdicts: a pipeline that could not be waited for is unanswered, and the other repositories are still asked" {
  OUTCOMES="$(@obj '.github' '{"state":"failure","url":"https://gh/9"}')"

  run --separate-stderr __pipelines__verdicts "$(staging)" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | .state]' <<< "$output")" '["unanswered","failure"]'
  assert_equal "$(wc -l < "$REPORTS")" "2"
}

@test "verdicts: the mirror is asked for its own run, and the repository this run is on is not" {
  export SHELLOPS_FORGE=gitlab
  green

  run --separate-stderr __pipelines__verdicts "$(internal)" abc123
  assert_success
  assert_equal "$(jq -c . <<< "$output")" '[{"repository":"mirror","forge":"forgejo","state":"success","url":"https://fj/7"}]'
  assert_equal "$(cat "$REPORTS")" "mirror forgejo abc123 null null null null"
}

@test "verdicts: on a run at the mirror's forge, that repository is the run and origin is asked" {
  export SHELLOPS_FORGE=forgejo
  green

  run --separate-stderr __pipelines__verdicts "$(internal)" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | .repository]' <<< "$output")" '["origin"]'
}

@test "verdicts: a repository on no forge is not asked, and the others are" {
  green

  run --separate-stderr __pipelines__verdicts "$(@arr "$(named plain "$(plain)")" "$(named staging-github "$(github)")")" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | .repository]' <<< "$output")" '["staging-github"]'
  assert_equal "$(wc -l < "$REPORTS")" "1"
}

@test "verdicts: a repository this run is on, alone, answers nothing" {
  export SHELLOPS_FORGE=gitlab

  run --separate-stderr __pipelines__verdicts "$(@arr "$(named origin "$(origin)")")" abc123
  assert_success
  assert_equal "$(json_of "$output")" "[]"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "pipelines__verdicts: every push lands before any pipeline is waited for, and each verdict carries its repository" {
  export SHELLOPS_FORGE=gitlab
  green
  __pipelines__report() { cat "$REACHES" >> "$REPORTS"; printf '{"state":"success","url":"https://run"}\n'; }

  run --separate-stderr pipelines__verdicts "$(@concat "$(internal)" "$(staging)")" abc123
  assert_success
  assert_equal "$(jq -c '[.[] | [.repository, .forge, .state]]' <<< "$output")" '[["mirror","forgejo","success"],["staging-gitlab","gitlab","success"],["staging-github","github","success"]]'
  assert_equal "$(head -2 "$REPORTS")" "staging-gitlab candidate abc123
staging-github candidate abc123"
}
