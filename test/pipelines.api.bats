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
    @get __setup__first "$2" '.forge'
    @get __outcome "$OUTCOMES" ".$__setup__first" ''
    [ -n "$__outcome" ] || return 1
    printf '%s\n' "$__outcome"
  }

  export GITLAB_PROMOTION_TOKEN=gl GITHUB_PROMOTION_TOKEN=gh
}

gitlab_com() {
  @obj __gitlab_com__out '.kind' worktree '.forge' gitlab '.remote' staging-gitlab '.host' https://gitlab.com '.owner' creature-workshop/staging '.repo' shellops '.user' oauth2 '.token_env' GITLAB_PROMOTION_TOKEN
  println "$__gitlab_com__out"
}

github() {
  @obj __github__out '.kind' worktree '.forge' github '.remote' staging-github '.host' https://github.com '.owner' creature-workshop '.repo' shellops-staging '.user' x-access-token '.token_env' GITHUB_PROMOTION_TOKEN
  println "$__github__out"
}

origin() {
  @obj __origin__out '.kind' worktree '.remote' origin '.forge' gitlab
  println "$__origin__out"
}

mirror() {
  @true __mirror__mirrored
  @obj __mirror__out '.kind' worktree '.forge' forgejo '.mirrored' "$__mirror__mirrored"
  println "$__mirror__out"
}

# A repository git alone reaches, on no forge.
plain() {
  @obj __plain__out '.kind' worktree '.remote' plain
  println "$__plain__out"
}

# The repository <repository> under the name <name>, as the ladder hands it over.
named() {
  @obj __named__out '.name' "$1" '.repository' "$2"
  println "$__named__out"
}

# The two staging copies on the public hosts.
staging() {
  @arr __staging__out "$(named staging-gitlab "$(gitlab_com)")" "$(named staging-github "$(github)")"
  println "$__staging__out"
}

# The box's GitLab and the Forgejo it mirrors to.
internal() {
  @arr __internal__out "$(named origin "$(origin)")" "$(named mirror "$(mirror)")"
  println "$__internal__out"
}

green() {
  @obj OUTCOMES '.gitlab' '{"state":"success","url":"https://gl/1"}' '.github' '{"state":"success","url":"https://gh/1"}' '.forgejo' '{"state":"success","url":"https://fj/7"}'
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
  @arr value "$(named plain "$(plain)")"
  run __pipelines__stage_all "$value" abc123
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
  assert_equal "$(json_of "$output")" '[{"repository":"staging-gitlab","forge":"gitlab","state":"success","url":"https://gl/1"},{"repository":"staging-github","forge":"github","state":"success","url":"https://gh/1"}]'
  assert_equal "$(cat "$REPORTS")" "staging-gitlab gitlab abc123 creature-workshop/staging shellops https://gitlab.com GITLAB_PROMOTION_TOKEN
staging-github github abc123 creature-workshop shellops-staging https://github.com GITHUB_PROMOTION_TOKEN"
}

@test "verdicts: a pipeline that could not be waited for is unanswered, and the other repositories are still asked" {
  @obj OUTCOMES '.github' '{"state":"failure","url":"https://gh/9"}'

  run --separate-stderr __pipelines__verdicts "$(staging)" abc123
  assert_success
  assert_equal "$(plucked "$output" .state)" '["unanswered","failure"]'
  assert_equal "$(wc -l < "$REPORTS")" "2"
}

@test "verdicts: the mirror is asked for its own run, and the repository this run is on is not" {
  export SHELLOPS_FORGE=gitlab
  green

  run --separate-stderr __pipelines__verdicts "$(internal)" abc123
  assert_success
  assert_equal "$(json_of "$output")" '[{"repository":"mirror","forge":"forgejo","state":"success","url":"https://fj/7"}]'
  assert_equal "$(cat "$REPORTS")" "mirror forgejo abc123 null null null null"
}

@test "verdicts: on a run at the mirror's forge, that repository is the run and origin is asked" {
  export SHELLOPS_FORGE=forgejo
  green

  run --separate-stderr __pipelines__verdicts "$(internal)" abc123
  assert_success
  assert_equal "$(plucked "$output" .repository)" '["origin"]'
}

@test "verdicts: a repository on no forge is not asked, and the others are" {
  green

  @arr value "$(named plain "$(plain)")" "$(named staging-github "$(github)")"
  run --separate-stderr __pipelines__verdicts "$value" abc123
  assert_success
  assert_equal "$(plucked "$output" .repository)" '["staging-github"]'
  assert_equal "$(wc -l < "$REPORTS")" "1"
}

@test "verdicts: a repository this run is on, alone, answers nothing" {
  export SHELLOPS_FORGE=gitlab

  @arr value "$(named origin "$(origin)")"
  run --separate-stderr __pipelines__verdicts "$value" abc123
  assert_success
  assert_equal "$(json_of "$output")" "[]"
  assert_equal "$(cat "$REPORTS")" ""
}

@test "pipelines__verdicts: every push lands before any pipeline is waited for, and each verdict carries its repository" {
  export SHELLOPS_FORGE=gitlab
  green
  __pipelines__report() { cat "$REACHES" >> "$REPORTS"; printf '{"state":"success","url":"https://run"}\n'; }

  @concat combined "$(internal)" "$(staging)"
  run --separate-stderr pipelines__verdicts "$combined" abc123
  assert_success
  assert_equal "$(picked_each "$output" repository forge state)" \
    '[{"repository":"mirror","forge":"forgejo","state":"success"},{"repository":"staging-gitlab","forge":"gitlab","state":"success"},{"repository":"staging-github","forge":"github","state":"success"}]'
  assert_equal "$(head -2 "$REPORTS")" "staging-gitlab candidate abc123
staging-github candidate abc123"
}
