#!/usr/bin/env bats
# lib/git/trees: git__trees__fetch checks one commit of a repository out,
# that commit alone, and inside a git hook leaves the hook's repository as
# it is; a commit the forge does not hold fails; git__trees__gitlinks
# lists the submodules a checkout pins; a repository resolves against the
# one that named it; in a CI job a URL on the CI server carries the job
# token; and a repository's origin is found, or its absence named. Two
# strata forges dated the same second are different commits when their
# messages differ.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/trees/fixtures.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  COMMIT="$(git__trees__fixture_strata_forge "$FORGE")"
  TREE="$BATS_TEST_TMPDIR/tree"
}

@test "git__trees__fetch: checks the commit out at the directory, and fetches that commit alone" {
  __later="$(git__trees__fixture_later "$FORGE/shell-logs.git" shell/log/later.sh '# a later logger')"

  git__trees__fetch "$FORGE/shell-logs.git" "$__later" "$TREE"

  assert [ -f "$TREE/shell/log/api.sh" ]
  assert [ -f "$TREE/shell/log/later.sh" ]
  assert_equal "$(git -C "$TREE" rev-parse HEAD)" "$__later"
  assert_equal "$(git -C "$TREE" rev-list --count HEAD)" 1
}

@test "git__trees__fetch: a commit the forge does not hold fails, printing nothing" {
  __absent=0000000000000000000000000000000000000001

  run git__trees__fetch "$FORGE/strata.git" "$__absent" "$TREE"

  assert_failure
  assert_output ""
}

@test "git__trees__fetch: inside a git hook, it fetches into the directory and leaves the hook's repository as it is" {
  __hooked="$BATS_TEST_TMPDIR/hooked"
  git init -q -b main "$__hooked"
  git__trees__fixture_identity "$__hooked"
  git -C "$__hooked" commit -q --allow-empty -m first
  __head="$(git -C "$__hooked" rev-parse HEAD)"

  GIT_DIR="$__hooked/.git" GIT_WORK_TREE="$__hooked" GIT_INDEX_FILE="$__hooked/.git/index" \
    git__trees__fetch "$FORGE/strata.git" "$COMMIT" "$TREE"

  assert [ -f "$TREE/shell/silt/api.sh" ]
  assert_equal "$(git -C "$__hooked" rev-parse HEAD)" "$__head"
  assert_equal "$(ls "$__hooked")" ""
}

@test "git__trees__gitlinks: the submodules the checkout pins, each with its commit, and nothing for a checkout that pins none" {
  git__trees__fetch "$FORGE/strata.git" "$COMMIT" "$TREE"
  __logs="$(git -C "$FORGE/shell-logs.git" rev-parse main)"
  __ops="$(git -C "$FORGE/shellops.git" rev-parse main)"

  run git__trees__gitlinks "$TREE"
  assert_success
  assert_line "shell/.logs $__logs"
  assert_line "shell/.ops $__ops"
  assert_equal "${#lines[@]}" 2

  git__trees__fetch "$FORGE/shell-logs.git" "$__logs" "$BATS_TEST_TMPDIR/logs"
  run git__trees__gitlinks "$BATS_TEST_TMPDIR/logs"
  assert_success
  assert_output ""
}

@test "git__trees__url: a URL or an absolute path as it is, and a relative repository joined to the one that named it" {
  assert_equal "$(git__trees__url ../strata.git https://forge/ksoft/shellops.git)" "https://forge/ksoft/strata.git"
  assert_equal "$(git__trees__url ../libraries/shell-goldens.git https://forge/ksoft/strata.git)" "https://forge/ksoft/libraries/shell-goldens.git"
  assert_equal "$(git__trees__url ../../other/tool.git https://forge/ksoft/strata.git)" "https://forge/other/tool.git"
  assert_equal "$(git__trees__url /forge/strata.git https://forge/ksoft/shellops.git)" "/forge/strata.git"
  assert_equal "$(git__trees__url git@forge:ksoft/strata.git https://forge/ksoft/shellops.git)" "git@forge:ksoft/strata.git"
  assert_equal "$(git__trees__url https://elsewhere/strata.git https://forge/ksoft/shellops.git)" "https://elsewhere/strata.git"
}

@test "git__trees__fetch_url: in a CI job a URL on the CI server carries the job token, and every other URL, or any URL outside a job, is as it is" {
  CI_SERVER_URL=https://forge CI_JOB_TOKEN=t run git__trees__fetch_url https://forge/ksoft/strata.git
  assert_output "https://gitlab-ci-token:t@forge/ksoft/strata.git"
  CI_SERVER_URL=https://forge CI_JOB_TOKEN=t run git__trees__fetch_url https://elsewhere/strata.git
  assert_output "https://elsewhere/strata.git"
  CI_SERVER_URL=https://forge CI_JOB_TOKEN=t run git__trees__fetch_url https://forge.example/strata.git
  assert_output "https://forge.example/strata.git"
  CI_SERVER_URL=https://forge CI_JOB_TOKEN='' run git__trees__fetch_url https://forge/ksoft/strata.git
  assert_output "https://forge/ksoft/strata.git"
  CI_SERVER_URL='' CI_JOB_TOKEN=t run git__trees__fetch_url https://forge/ksoft/strata.git
  assert_output "https://forge/ksoft/strata.git"
}

@test "git__trees__url_is_absolute: true for a URL with a scheme, an absolute path or an scp-like address, false for a relative path" {
  assert_equal "$(git__trees__url_is_absolute https://forge/ksoft/strata.git)" true
  assert_equal "$(git__trees__url_is_absolute /forge/strata.git)" true
  assert_equal "$(git__trees__url_is_absolute git@forge:ksoft/strata.git)" true
  assert_equal "$(git__trees__url_is_absolute ../strata.git)" false
  assert_equal "$(git__trees__url_is_absolute strata.git)" false
}

@test "git__trees__fixture_strata_forge: two forges dated the same second are different commits when their messages differ" {
  __date="2020-01-01T00:00:00Z"
  __one="$(
    GIT_AUTHOR_DATE="$__date" GIT_COMMITTER_DATE="$__date" \
      git__trees__fixture_strata_forge "$BATS_TEST_TMPDIR/one" one
  )"
  __two="$(
    GIT_AUTHOR_DATE="$__date" GIT_COMMITTER_DATE="$__date" \
      git__trees__fixture_strata_forge "$BATS_TEST_TMPDIR/two" two
  )"

  assert [ "$__one" != "$__two" ]
}

@test "git__trees__origin: the repository's origin, and a refusal naming the repository when it has none" {
  __host="$BATS_TEST_TMPDIR/host"
  git__trees__fixture_host "$__host" "$FORGE"
  assert_equal "$(git__trees__origin "$__host")" "$FORGE/host.git"

  mkdir -p "$TREE"
  run git__trees__origin "$TREE"
  assert_failure
  assert_output --partial "$TREE has no origin"
}
