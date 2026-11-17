#!/usr/bin/env bats
# Covers lib/git/repository.sh and the worktree repository: a ref checked
# out as a worktree with the token its tip is, a ref the remote has not yet
# starting from no files, a commit as the author, an update under a lease that
# refuses a moved ref, a force that moves a ref whatever it held, a tag pushed,
# an archive of the files alone, and a checkout removed and pruned. Runs against a bare repository standing in for the remote.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/git/repository.sh"
  import "$SHELLOPS_DIR/lib/git/fixtures.sh"

  FORGE="$(git__fixture_bare_remote "$BATS_TEST_TMPDIR/forge.git")"
  CLONE="$(git__fixture_clone "$FORGE" "$BATS_TEST_TMPDIR/clone")"
  export PROJ="$CLONE"
  unset FORGE_ADMIN_TOKEN GIT_CONFIG_COUNT GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
  cd "$CLONE" || exit 1
}

origin_worktree() {
  @obj __origin_worktree__out '.kind' worktree '.remote' origin
  println "$__origin_worktree__out"
}

@test "git__repository__names: every repository plugin under lib, worktree among them" {
  run git__repository__names
  assert_success
  @len count "$output"
  assert_equal "$count" "$(find "$SHELLOPS_DIR/lib" -name '*.repository.op.sh' | wc -l)"
  assert_output --partial '"worktree"'
}

@test "git__repository__kind_of: the plugin a repository names, and none or an unknown one refused" {
  run git__repository__kind_of "$(origin_worktree)"
  assert_success
  assert_output worktree

  @obj remote '.remote' origin
  run git__repository__kind_of "$remote"
  assert_failure
  assert_output --partial "a repository names its kind, and this one does not"

  @obj balloon '.kind' balloon
  run git__repository__kind_of "$balloon"
  assert_failure
  assert_output --partial "Unknown repository: balloon"
}

@test "checkout: a ref the remote has starts at its tip, which is the token; one it has not starts from no files, with an empty token" {
  run git__repository__checkout "$(origin_worktree)" main "$BATS_TEST_TMPDIR/at-main"
  assert_success
  assert_output "$(git -C "$CLONE" rev-parse origin/main)"

  run git__repository__checkout "$(origin_worktree)" published "$BATS_TEST_TMPDIR/at-published"
  assert_success
  assert_output ""
  assert [ -e "$BATS_TEST_TMPDIR/at-published/.git" ]
  assert_equal "$(find "$BATS_TEST_TMPDIR/at-published" -mindepth 1 -not -name .git | wc -l | tr -d ' ')" 0
}

@test "commit and update: the branch is created on the remote as the author, a stale token is refused, and the next checkout's token is the pushed commit" {
  TOKEN="$(git__repository__checkout "$(origin_worktree)" published "$BATS_TEST_TMPDIR/w")"
  printf 'hello\n' > "$BATS_TEST_TMPDIR/w/hello.md"
  git__repository__commit "$(origin_worktree)" "$BATS_TEST_TMPDIR/w" "docs: hello" Bot bot@example.com

  run git__repository__update "$(origin_worktree)" published "$TOKEN" "$(git__repository__head "$(origin_worktree)" "$BATS_TEST_TMPDIR/w")"
  assert_success
  git -C "$CLONE" fetch -q origin published
  assert_equal "$(git -C "$CLONE" log -1 --format='%an <%ae> %s' FETCH_HEAD)" "Bot <bot@example.com> docs: hello"

  printf 'again\n' > "$BATS_TEST_TMPDIR/w/again.md"
  git__repository__commit "$(origin_worktree)" "$BATS_TEST_TMPDIR/w" "docs: again" Bot bot@example.com
  run git__repository__update "$(origin_worktree)" published "$TOKEN" "$(git__repository__head "$(origin_worktree)" "$BATS_TEST_TMPDIR/w")"
  assert_failure
  assert_equal "$(git -C "$CLONE" rev-parse FETCH_HEAD)" "$(git -C "$CLONE" rev-parse origin/published)"

  run git__repository__checkout "$(origin_worktree)" published "$BATS_TEST_TMPDIR/w2"
  assert_success
  assert_output "$(git -C "$CLONE" rev-parse FETCH_HEAD)"
  assert [ -f "$BATS_TEST_TMPDIR/w2/hello.md" ]
  assert [ ! -e "$BATS_TEST_TMPDIR/w2/again.md" ]
}

@test "tip and head: the commit a ref points at on the remote, nothing for a ref it lacks, and the commit a checkout is at" {
  assert_equal "$(git__repository__tip "$(origin_worktree)" main)" "$(git -C "$CLONE" rev-parse origin/main)"
  assert_equal "$(git__repository__tip "$(origin_worktree)" published)" ""

  git__repository__checkout "$(origin_worktree)" main "$BATS_TEST_TMPDIR/w" > /dev/null
  assert_equal "$(git__repository__head "$(origin_worktree)" "$BATS_TEST_TMPDIR/w")" "$(git -C "$CLONE" rev-parse origin/main)"
}

@test "force: creates the branch on the remote, and moves it whatever it held" {
  run git__repository__force "$(origin_worktree)" released "$(git -C "$CLONE" rev-parse origin/main)"
  assert_success
  assert_equal "$(git__repository__tip "$(origin_worktree)" released)" "$(git -C "$CLONE" rev-parse origin/main)"

  git -C "$CLONE" commit -q --allow-empty -m "later"
  run git__repository__force "$(origin_worktree)" released "$(git -C "$CLONE" rev-parse HEAD)"
  assert_success
  assert_equal "$(git__repository__tip "$(origin_worktree)" released)" "$(git -C "$CLONE" rev-parse HEAD)"
}

@test "tag: pushes a tag the clone holds to the remote, and a repository naming no remote keeps it to the clone" {
  git -C "$CLONE" tag -a -m 1.2.0 1.2.0
  run git__repository__tag "$(origin_worktree)" 1.2.0
  assert_success
  assert_equal "$(git -C "$FORGE" rev-parse '1.2.0^{commit}')" "$(git -C "$CLONE" rev-parse HEAD)"

  @obj worktree '.kind' worktree
  run git__repository__tag "$worktree" 1.2.0
  assert_success
}

@test "commit: nothing changed commits nothing" {
  TOKEN="$(git__repository__checkout "$(origin_worktree)" main "$BATS_TEST_TMPDIR/w")"
  git__repository__commit "$(origin_worktree)" "$BATS_TEST_TMPDIR/w" "nothing" Bot bot@example.com
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/w" rev-parse HEAD)" "$TOKEN"
}

@test "archive: the committed files, and nothing of the repository" {
  git__repository__checkout "$(origin_worktree)" published "$BATS_TEST_TMPDIR/w" > /dev/null
  mkdir -p "$BATS_TEST_TMPDIR/w/lib"
  printf 'hello\n' > "$BATS_TEST_TMPDIR/w/lib/greet.md"
  git__repository__commit "$(origin_worktree)" "$BATS_TEST_TMPDIR/w" "docs: greet" Bot bot@example.com

  run git__repository__archive "$(origin_worktree)" "$BATS_TEST_TMPDIR/w" "$BATS_TEST_TMPDIR/out"
  assert_success
  assert [ -f "$BATS_TEST_TMPDIR/out/lib/greet.md" ]
  assert [ ! -e "$BATS_TEST_TMPDIR/out/.git" ]
}

@test "remove and prune: the checkout is gone and the worktree list forgets it" {
  git__repository__checkout "$(origin_worktree)" main "$BATS_TEST_TMPDIR/w" > /dev/null
  assert_equal "$(git -C "$CLONE" worktree list | wc -l | tr -d ' ')" 2

  git__repository__remove "$(origin_worktree)" "$BATS_TEST_TMPDIR/w"
  git__repository__prune "$(origin_worktree)"
  assert [ ! -d "$BATS_TEST_TMPDIR/w" ]
  assert_equal "$(git -C "$CLONE" worktree list | wc -l | tr -d ' ')" 1
}
