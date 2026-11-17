#!/usr/bin/env bats
# Covers the branch site (lib/git/_branch_site.sh, reached through
# lib/sites/api.sh): a version put at the site moves its branch on the
# remote to the commit, under a lease on a checkout's token or, for a
# promotion, under the provenance rule: the first put creates the branch, a
# vouched branch is force-moved, a rewritten version record is vouched for
# by its twin, an unvouched side commit stops the move with its SHA, a branch
# already at the commit is left alone, a tag in the version is pushed first,
# a mirrored repository takes nothing, and a commit the clone lacks, a site
# without a branch and a version without a commit are refused; each against
# a bare origin.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import \
    "$SHELLOPS_DIR/lib/git/repository.sh" \
    "$SHELLOPS_DIR/lib/releases/record/api.sh" \
    "$SHELLOPS_DIR/lib/sites/api.sh"

  TMPROOT="$(mktemp -d)"
  make_origin_and_clone
  export PROJ="$WORK"
  unset FORGE_ADMIN_TOKEN GIT_CONFIG_COUNT GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A commit dated in the past, so a later cherry-pick of it gets its own SHA.
commit_dated() {
  GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z" git_w commit -q "$@"
}

# A bare origin whose main holds seed, A and B, and a clone of it.
make_origin_and_clone() {
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"
  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  echo seed > "$WORK/file"; git_w add file; commit_dated -m seed
  git_w tag -a -m seed seed
  echo a > "$WORK/a"; git_w add a; commit_dated -m "A: add a"
  echo b > "$WORK/b"; git_w add b; commit_dated -m "B: add b"
  git_w remote add origin "$ORIGIN"
  git_w push -q -u origin main
}

# released on origin at the seed commit.
released_at_seed() {
  git_w push -q origin "seed^{commit}:refs/heads/released"
}

origin_tip() {
  git -C "$ORIGIN" rev-parse "refs/heads/$1"
}

origin_repository() {
  @obj __origin_repository__out '.kind' worktree '.remote' origin
  println "$__origin_repository__out"
}

# The branch site released, in the origin repository.
released_site() {
  @obj __released_site__out '.kind' branch '.branch' released '.repository' "$(origin_repository)"
  println "$__released_site__out"
}

@test "the branch site is registered, and answers its summary" {
  run sites__summary branch
  assert_success
  assert_output --partial "One branch of a repository"
}

@test "put: creates the branch on the remote when it has none" {
  local target
  target="$(git_w rev-parse main)"

  @obj commit '.commit' "$target"
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "Moved released on origin: (none) -> ${target}."
  assert_equal "$(origin_tip released)" "$target"
}

@test "put: the site's repository names the remote the branch is on" {
  git_w remote add upstream "$ORIGIN"
  local target
  target="$(git_w rev-parse main)"

  @obj repository '.kind' worktree '.remote' upstream
  @obj branch '.kind' branch '.branch' released '.repository' "$repository"
  @obj commit '.commit' "$target"
  run sites__put released "$branch" "$commit"
  assert_success
  assert_output --partial "Moved released on upstream: (none) -> ${target}."
}

@test "put: force-moves a branch the commit holds everything of" {
  released_at_seed
  local target
  target="$(git_w rev-parse main)"

  @obj commit '.commit' "$target"
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "released on origin: 0 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "put: moves past a hotfix that was picked from the commit with -x" {
  released_at_seed
  git_w checkout -q -b released origin/released
  git_w cherry-pick -x "$(git_w rev-parse main~1)"
  git_w push -q origin released
  git_w checkout -q main
  local target
  target="$(git_w rev-parse main)"

  @obj commit '.commit' "$target"
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "released on origin: 1 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "put: a side commit the commit never received stops the move and is named" {
  released_at_seed
  git_w checkout -q -b released origin/released
  echo side > "$WORK/side"; git_w add side; commit_dated -m "side work"
  local side
  side="$(git_w rev-parse released)"
  git_w push -q origin released
  git_w checkout -q main

  @obj commit '.commit' "$(git_w rev-parse main)"
  run sites__put released "$(released_site)" "$commit"
  assert_failure
  assert_output --partial "refusing to move released on origin: commit ${side} has no cherry-pick trailer"
  assert_equal "$(origin_tip released)" "$side"
}

@test "put: a branch already at the commit is left alone" {
  local target
  target="$(git_w rev-parse main)"
  git_w push -q origin "main:refs/heads/released"

  @obj commit '.commit' "$target"
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "already at ${target}; nothing to move."
}

@test "put: a tag in the version is pushed to the repository before the branch moves" {
  local target
  target="$(git_w rev-parse main)"
  git_w tag -a -m 1.2.0 1.2.0

  @obj commit '.commit' "$target" '.tag' 1.2.0
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "Pushed 1.2.0 to origin (origin)."
  assert_equal "$(git -C "$ORIGIN" rev-parse '1.2.0^{commit}')" "$target"
  assert_equal "$(origin_tip released)" "$target"
}

@test "put: a mirrored repository takes nothing" {
  @true mirrored
  @obj repository '.kind' worktree '.forge' forgejo '.mirrored' "$mirrored"
  @obj branch '.kind' branch '.branch' main '.repository' "$repository"
  @obj commit '.commit' "$(git_w rev-parse main)"
  run sites__put mirror "$branch" "$commit"
  assert_success
  assert_output --partial "forgejo is mirrored"
}

@test "put: a commit this clone does not hold is refused" {
  @obj commit '.commit' 0123456789abcdef0123456789abcdef01234567
  run sites__put released "$(released_site)" "$commit"
  assert_failure
  assert_output --partial "is not a commit this clone holds"
}

@test "put: a site naming no branch, and a version naming no commit, are refused" {
  @obj branch '.kind' branch '.repository' "$(origin_repository)"
  @obj commit '.commit' "$(git_w rev-parse main)"
  run sites__put released "$branch" "$commit"
  assert_failure
  assert_output --partial "a branch site names its branch, and released does not"

  @obj tag '.tag' 1.2.0
  run sites__put released "$(released_site)" "$tag"
  assert_failure
  assert_output --partial "a version names its commit, and this one does not"
}

@test "put: moves a branch off a version record the commit rewrote in the release files alone" {
  releases__record__set_latest 1.0.0 "$WORK"
  git_w add .ops/lock
  commit_dated -m "record 1"
  git_w push -q origin "main:refs/heads/released"
  releases__record__set_latest 2.0.0 "$WORK"
  git_w add .ops/lock
  git_w commit -q --amend -m "record 2"
  git_w push -q --force origin main
  local target
  target="$(git_w rev-parse main)"

  @obj commit '.commit' "$target"
  run sites__put released "$(released_site)" "$commit"
  assert_success
  assert_output --partial "released on origin: 1 side commit(s) vouched for."
  assert_equal "$(origin_tip released)" "$target"
}

@test "put with a lease: moves the branch to a committed checkout when the token is still the tip, and refuses a stale token" {
  # The branch does not exist yet, so the checkout starts it from a root
  # commit, which needs an identity in the repository, as a site's ingest
  # configures the bot before it checks out.
  git_w config user.name Bot
  git_w config user.email bot@example.com
  TOKEN="$(git__repository__checkout "$(origin_repository)" published "$BATS_TEST_TMPDIR/w")"
  printf 'hello\n' > "$BATS_TEST_TMPDIR/w/hello.md"
  git__repository__commit "$(origin_repository)" "$BATS_TEST_TMPDIR/w" "docs: hello" Bot bot@example.com
  commit="$(git__repository__head "$(origin_repository)" "$BATS_TEST_TMPDIR/w")"

  @obj branch '.kind' branch '.branch' published '.repository' "$(origin_repository)"
  @obj first '.commit' "$commit" '.lease' "$TOKEN"
  run sites__put docs "$branch" "$first"
  assert_success
  assert_equal "$(origin_tip published)" "$commit"

  printf 'again\n' > "$BATS_TEST_TMPDIR/w/again.md"
  git__repository__commit "$(origin_repository)" "$BATS_TEST_TMPDIR/w" "docs: again" Bot bot@example.com
  @obj branch '.kind' branch '.branch' published '.repository' "$(origin_repository)"
  @obj first '.commit' "$(git__repository__head "$(origin_repository)" "$BATS_TEST_TMPDIR/w")" '.lease' "$TOKEN"
  run sites__put docs "$branch" "$first"
  assert_failure
  assert_equal "$(origin_tip published)" "$commit"
}
