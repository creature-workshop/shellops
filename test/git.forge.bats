#!/usr/bin/env bats
# Covers lib/git/forge.sh: what a repository knows about the forge it
# lives on: the name a reader knows it by, whether it lives on a forge at
# all, whether it has a host, whether it is fed by mirror, whether it is the
# one this run is on, the branch a candidate runs on, and the clone readied
# for a repository on another host. The git primitives are recorded rather
# than run.
# shellcheck disable=SC2030,SC2031,SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/forge.sh"

  GIT="$BATS_TEST_TMPDIR/git"
  : > "$GIT"
  git__remote_set() { printf 'remote %s %s\n' "$1" "$2" >> "$GIT"; }
  git__authorize_host() { printf 'authorize %s %s %s\n' "$1" "$2" "$3" >> "$GIT"; }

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

@test "name: the forge adaptor's name, or the remote for a repository naming none" {
  assert_equal "$(git__forge__name "$(github)")" github
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__name "$worktree")" origin
}

@test "on_forge: a repository naming an adaptor lives on a forge; one naming none is reached by git alone" {
  assert_equal "$(git__forge__named "$(github)")" true
  @obj worktree '.kind' worktree '.remote' origin '.forge' gitlab
  assert_equal "$(git__forge__named "$worktree")" true
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__named "$worktree")" false
}

@test "hosted and mirrored: a copy elsewhere names a host; a mirror says so" {
  assert_equal "$(git__forge__hosted "$(github)")" true
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__hosted "$worktree")" false
  @true mirrored
  @obj worktree '.kind' worktree '.forge' forgejo '.mirrored' "$mirrored"
  assert_equal "$(git__forge__mirrored "$worktree")" true
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__mirrored "$worktree")" false
}

@test "is_this_run: the repository naming this run's forge and no host, and no other; one on no forge is not" {
  export SHELLOPS_FORGE=gitlab
  @obj worktree '.kind' worktree '.remote' origin '.forge' gitlab
  assert_equal "$(git__forge__is_this_run "$worktree")" true
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__is_this_run "$worktree")" false
  @true mirrored
  @obj worktree '.kind' worktree '.forge' forgejo '.mirrored' "$mirrored"
  assert_equal "$(git__forge__is_this_run "$worktree")" false
  assert_equal "$(git__forge__is_this_run "$(gitlab_com)")" false

  export SHELLOPS_FORGE=forgejo
  @obj worktree '.kind' worktree '.remote' origin '.forge' gitlab
  assert_equal "$(git__forge__is_this_run "$worktree")" false
}

@test "candidate_branch: candidate, unless the repository names another" {
  @obj worktree '.kind' worktree '.remote' origin
  assert_equal "$(git__forge__candidate_branch "$worktree")" candidate
  @obj worktree '.kind' worktree '.remote' elsewhere '.candidate' next
  assert_equal "$(git__forge__candidate_branch "$worktree")" next
}

@test "ready: a repository naming only a remote is reached as it is, and the clone is left alone" {
  @obj worktree '.kind' worktree '.remote' origin
  run git__forge__ready "$worktree"
  assert_success
  assert_output origin
  assert_equal "$(cat "$GIT")" ""
}

@test "ready: a repository naming a host has its remote pointed at the repository there and the host authorized with its token variable" {
  run git__forge__ready "$(github)"
  assert_success
  assert_output staging-github
  assert_equal "$(cat "$GIT")" "remote staging-github https://github.com/creature-workshop/shellops-staging.git
authorize https://github.com x-access-token GITHUB_PROMOTION_TOKEN"
}

@test "ready: a subgroup's path is the owner" {
  run git__forge__ready "$(gitlab_com)"
  assert_success
  assert_output staging-gitlab
  assert_equal "$(cat "$GIT")" "remote staging-gitlab https://gitlab.com/creature-workshop/staging/shellops.git
authorize https://gitlab.com oauth2 GITLAB_PROMOTION_TOKEN"
}

@test "ready: a repository naming no remote is refused" {
  @obj paths '.kind' worktree '.forge' github '.host' https://github.com
  run git__forge__ready "$paths"
  assert_failure
  assert_output --partial "names the remote this clone reaches it by, and this one does not"
}

@test "ready: a repository with a host whose token variable is unset is refused, naming the variable" {
  unset GITHUB_PROMOTION_TOKEN

  run git__forge__ready "$(github)"
  assert_failure
  assert_output --partial "GITHUB_PROMOTION_TOKEN is unset"
  assert_equal "$(cat "$GIT")" ""
}

@test "ready: a repository with a host naming no token variable is refused" {
  @obj paths '.kind' worktree '.forge' github '.remote' r '.host' https://github.com '.owner' o '.repo' r
  run git__forge__ready "$paths"
  assert_failure
  assert_output --partial "names the variable its token is in, and this one does not"
}
