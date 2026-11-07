#!/usr/bin/env bats
# lib/git/trees: git__trees__ensure fetches a commit of a repository into
# the cache as plain files, with the submodules it pins listed beside it;
# asked again it fetches nothing; a second commit sits beside the first,
# and git__trees__prune removes the trees a caller no longer names; a
# commit the forge does not hold fails, naming it, and leaves nothing
# behind; a mount links one tree into another by a relative path; a
# repository resolves against the one that named it; and a dependency's
# variable is its name in upper case.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/trees/fixtures.sh"

  FORGE="$BATS_TEST_TMPDIR/forge"
  mkdir -p "$FORGE"
  COMMIT="$(git__trees__fixture_strata_forge "$FORGE")"
  CACHE="$BATS_TEST_TMPDIR/cache"
  mkdir -p "$CACHE"
}

# The names of the entries under the cache directory $1, sorted and space-joined.
entries_under() {
  find "$1" -mindepth 1 -maxdepth 1 -printf '%f\n' | sort | tr '\n' ' '
}

# The names $@, sorted and space-joined the way entries_under prints them.
sorted() {
  printf '%s\n' "$@" | sort | tr '\n' ' '
}

@test "git__trees__ensure: fetches the commit as plain files, lists the submodules it pins beside it, and sets the entry" {
  git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"

  assert_equal "$__git__trees__entry__dir" "$CACHE/strata/$COMMIT"
  assert [ -f "$CACHE/strata/$COMMIT/shell/silt/api.sh" ]
  assert [ ! -e "$CACHE/strata/$COMMIT/.git" ]
  assert [ ! -e "$CACHE/strata/$COMMIT/shell/.logs/shell" ]

  run git__trees__gitlinks "$CACHE" strata "$COMMIT"
  assert_success
  assert_line --partial "shell/.logs "
  assert_line --partial "shell/.ops "
  assert_equal "${#lines[@]}" 2
}

@test "git__trees__ensure: asked again for a commit that is present, it fetches nothing" {
  git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  touch "$CACHE/strata/$COMMIT/marker"

  run git__trees__ensure "$CACHE" strata "$BATS_TEST_TMPDIR/nowhere.git" "$COMMIT"

  assert_success
  assert_output ""
  assert [ -f "$CACHE/strata/$COMMIT/marker" ]
}

@test "git__trees__ensure: a second commit is fetched beside the first, and git__trees__prune keeps the commits it names and another shell's fetch in flight" {
  git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  rm -rf "$FORGE"
  mkdir -p "$FORGE/again"
  __second="$(git__trees__fixture_strata_forge "$FORGE/again")"

  git__trees__ensure "$CACHE" strata "$FORGE/again/strata.git" "$__second"
  assert_equal "$__git__trees__entry__dir" "$CACHE/strata/$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT" "$COMMIT.gitlinks" "$__second" "$__second.gitlinks")"

  mkdir "$CACHE/strata/$COMMIT.4242"
  touch "$CACHE/strata/$COMMIT.4242.gitlinks"
  git__trees__prune "$CACHE" strata "$COMMIT" "$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT" "$COMMIT.gitlinks" "$COMMIT.4242" "$COMMIT.4242.gitlinks" "$__second" "$__second.gitlinks")"

  git__trees__prune "$CACHE" strata "$__second"
  assert_equal "$(entries_under "$CACHE/strata")" "$(sorted "$COMMIT.4242" "$COMMIT.4242.gitlinks" "$__second" "$__second.gitlinks")"
}

@test "git__trees__ensure: a commit the forge does not hold fails, naming the commit and the repository, and leaves nothing in the cache" {
  __absent=0000000000000000000000000000000000000001

  run git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$__absent"

  assert_failure
  assert_output --partial "strata at $__absent could not be fetched from $FORGE/strata.git"
  assert_equal "$(ls "$CACHE/strata" 2>/dev/null)" ""
}

@test "git__trees__ensure: inside a git hook, it fetches into the cache and leaves the hook's repository as it is" {
  __hooked="$BATS_TEST_TMPDIR/hooked"
  git init -q -b main "$__hooked"
  git__trees__fixture_identity "$__hooked"
  git -C "$__hooked" commit -q --allow-empty -m first
  __head="$(git -C "$__hooked" rev-parse HEAD)"

  GIT_DIR="$__hooked/.git" GIT_WORK_TREE="$__hooked" GIT_INDEX_FILE="$__hooked/.git/index" \
    git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"

  assert [ -f "$CACHE/strata/$COMMIT/shell/silt/api.sh" ]
  assert_equal "$(git -C "$__hooked" rev-parse HEAD)" "$__head"
  assert_equal "$(ls "$__hooked")" ""
}

@test "git__trees__mount: links one tree into another at the path it is pinned at, by a relative path the cache can move with" {
  git__trees__ensure "$CACHE" strata "$FORGE/strata.git" "$COMMIT"
  __logs="$(git -C "$FORGE/shell-logs.git" rev-parse main)"
  git__trees__ensure "$CACHE" shell-logs "$FORGE/shell-logs.git" "$__logs"

  git__trees__mount "$CACHE" strata "$COMMIT" shell/.logs shell-logs "$__logs"

  assert_equal "$(readlink "$CACHE/strata/$COMMIT/shell/.logs")" "../../../shell-logs/$__logs"
  assert [ -f "$CACHE/strata/$COMMIT/shell/.logs/shell/log/api.sh" ]
  run sh -c '. "$1/shell/silt/api.sh" && silt__fixture_answer' sh "$CACHE/strata/$COMMIT"
  assert_output "silt"
}

@test "git__trees__url: a URL or an absolute path as it is, and a relative repository joined to the one that named it" {
  assert_equal "$(git__trees__url ../strata.git https://forge/ksoft/shellops.git)" "https://forge/ksoft/strata.git"
  assert_equal "$(git__trees__url ../libraries/shell-goldens.git https://forge/ksoft/strata.git)" "https://forge/ksoft/libraries/shell-goldens.git"
  assert_equal "$(git__trees__url ../../other/tool.git https://forge/ksoft/strata.git)" "https://forge/other/tool.git"
  assert_equal "$(git__trees__url /forge/strata.git https://forge/ksoft/shellops.git)" "/forge/strata.git"
  assert_equal "$(git__trees__url git@forge:ksoft/strata.git https://forge/ksoft/shellops.git)" "git@forge:ksoft/strata.git"
  assert_equal "$(git__trees__url https://elsewhere/strata.git https://forge/ksoft/shellops.git)" "https://elsewhere/strata.git"
}

@test "git__trees__sibling: the repository beside another on the same host and owner, with its .git ending, and -staging on the name beside a staging copy" {
  assert_equal "$(git__trees__sibling https://forge/ksoft/strata.git shell-logs)" "https://forge/ksoft/shell-logs.git"
  assert_equal "$(git__trees__sibling https://forge/ksoft/libraries/shell-logs.git shell-goldens)" "https://forge/ksoft/libraries/shell-goldens.git"
  assert_equal "$(git__trees__sibling https://github.com/org/shellops-staging.git strata)" "https://github.com/org/strata-staging.git"
  assert_equal "$(git__trees__sibling https://gitlab.com/org/staging/shellops.git strata)" "https://gitlab.com/org/staging/strata.git"
  assert_equal "$(git__trees__sibling git@forge:ksoft/strata shell-logs)" "git@forge:ksoft/shell-logs"
  assert_equal "$(git__trees__sibling /forges/ksoft/strata.git shell-logs)" "/forges/ksoft/shell-logs.git"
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

@test "git__trees__variable: the dependency's name in upper case with a low line for each dash, and _DIR after it" {
  assert_equal "$(git__trees__variable strata)" "STRATA_DIR"
  assert_equal "$(git__trees__variable shell-logs)" "SHELL_LOGS_DIR"
}

@test "git__trees__origin: the repository's origin, and a refusal naming the repository when it has none" {
  __host="$BATS_TEST_TMPDIR/host"
  git__trees__fixture_host "$__host" "$FORGE"
  assert_equal "$(git__trees__origin "$__host")" "$FORGE/host.git"

  run git__trees__origin "$CACHE"
  assert_failure
  assert_output --partial "$CACHE has no origin"
}
