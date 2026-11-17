#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # bats runs each test in its own subshell
# Covers lib/git/remotes.sh: a remote named for a repository elsewhere, added
# or moved; a host authorized through shellops's credential helper, with the
# token in no file and never in a URL; and a tag pushed to a remote, which is quiet when the remote holds
# it at the same commit and refused when it holds it at another; the reads
# of a remote's refs and the pushes conditioned on what it holds; each
# against a bare remote.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/git/remotes.sh"

  TMPROOT="$(mktemp -d)"
  make_remote_and_clone
  export PROJ="$WORK"
  cd "$WORK" || return 1
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A bare remote, and a clone whose main holds seed and A, tagged 1.0.0 at A.
make_remote_and_clone() {
  REMOTE="$TMPROOT/elsewhere.git"
  WORK="$TMPROOT/work"

  git init -q --bare -b main "$REMOTE"
  git init -q -b main "$WORK"
  # git__publish_empty_commit commits in the clone with git's own identity, so
  # the clone names one rather than relying on the host's gitconfig.
  git -C "$WORK" config user.email t@t
  git -C "$WORK" config user.name t
  git -C "$WORK" config commit.gpgSign false
  echo seed > "$WORK/file"; git_w add file; git_w commit -q -m seed
  echo a > "$WORK/a"; git_w add a; git_w commit -q -m "A: add a"
  git_w tag -a -m 1.0.0 1.0.0
}

remote_tag() {
  git -C "$REMOTE" rev-parse --verify --quiet "refs/tags/$1^{commit}"
}

@test "git__remote_set: adds a remote the clone lacks" {
  run git__remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git__remote_set: moves a remote the clone has" {
  git_w remote add elsewhere /nowhere

  run git__remote_set elsewhere "$REMOTE"
  assert_success
  assert_equal "$(git_w remote get-url elsewhere)" "$REMOTE"
}

@test "git__authorize_host: names shellops's credential helper for the host on the repository's own config, with the token in no file" {
  run git__authorize_host https://gitlab.com oauth2 GITLAB_TOKEN_TEST
  assert_success
  assert_equal "$(git_w config --local --get credential.https://gitlab.com.helper)" "$SHELLOPS_DIR/actions/git/credential oauth2 GITLAB_TOKEN_TEST"
  assert_equal "$(git_w config --get-regexp 'remote\..*\.url' | grep -c secret || true)" "0"
  assert_equal "$(git_w config --local --get-regexp '.*' | grep -c 'extraheader' || true)" "0"
}

@test "git__push_tag: pushes a tag the remote lacks" {
  git__remote_set elsewhere "$REMOTE"

  run git__push_tag elsewhere 1.0.0
  assert_success
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse '1.0.0^{commit}')"
}

@test "git__push_tag: a tag the remote holds at the same commit is nothing to do" {
  git__remote_set elsewhere "$REMOTE"
  git__push_tag elsewhere 1.0.0

  run git__push_tag elsewhere 1.0.0
  assert_success
}

@test "git__push_tag: a tag the remote holds at another commit is refused" {
  git__remote_set elsewhere "$REMOTE"
  git__push_tag elsewhere 1.0.0
  git_w tag -d 1.0.0
  git_w tag -a -m again 1.0.0 HEAD~1

  run git__push_tag elsewhere 1.0.0
  assert_failure
  assert_equal "$(remote_tag 1.0.0)" "$(git_w rev-parse 'HEAD^{commit}')"
}

@test "git__publish_empty_commit: publishes a branch of one empty commit on top of the ref, leaving the checkout alone" {
  git__remote_set elsewhere "$REMOTE"
  local before
  before="$(git_w rev-parse HEAD)"

  run git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1"
  assert_success

  local published
  published="$(git -C "$REMOTE" rev-parse refs/heads/promote/1.1.0-rc.1)"
  assert_equal "$published" "$output"
  assert_equal "$(git -C "$REMOTE" rev-parse "$published^")" "$before"
  assert_equal "$(git -C "$REMOTE" rev-parse "$published^{tree}")" "$(git_w rev-parse 'main^{tree}')"
  assert_equal "$(git -C "$REMOTE" log -1 --format=%s "$published")" "promote: 1.1.0-rc.1"
  assert_equal "$(git_w rev-parse HEAD)" "$before"
  assert_equal "$(git_w rev-parse --abbrev-ref HEAD)" "main"
}

@test "git__publish_empty_commit: a branch the remote holds elsewhere is refused, never forced" {
  git__remote_set elsewhere "$REMOTE"
  local first
  first="$(git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1")"

  run git__publish_empty_commit elsewhere main promote/1.1.0-rc.1 "promote: 1.1.0-rc.1, again"
  assert_failure
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/promote/1.1.0-rc.1)" "$first"
}

@test "git__remotes__host: the host of an ssh URL, without the user or the port" {
  git_w remote add ssh ssh://git@gitlab.example.com:2223/group/sub/repo.git

  run git__remotes__host ssh
  assert_success
  assert_output "gitlab.example.com"
}

@test "git__remotes__host: the host of an scp-like URL" {
  git_w remote add scp git@gitlab.example.com:group/repo.git

  run git__remotes__host scp
  assert_success
  assert_output "gitlab.example.com"
}

@test "git__remotes__host: the host of an https URL carrying credentials" {
  git_w remote add https https://user:tok@gitlab.example.com/group/repo.git

  run git__remotes__host https
  assert_success
  assert_output "gitlab.example.com"
}

@test "git__remotes__host: fails for a remote the clone lacks" {
  run git__remotes__host nowhere
  assert_failure
  assert_output ""
}

@test "git__remotes__path: the path of an ssh URL, groups included, without .git" {
  git_w remote add ssh ssh://git@gitlab.example.com:2223/group/sub/repo.git

  run git__remotes__path ssh
  assert_success
  assert_output "group/sub/repo"
}

@test "git__remotes__path: the path of an scp-like URL" {
  git_w remote add scp git@gitlab.example.com:group/repo.git

  run git__remotes__path scp
  assert_success
  assert_output "group/repo"
}

@test "git__remotes__path: the path of an https URL carrying credentials" {
  git_w remote add https https://user:tok@gitlab.example.com/group/sub/repo.git

  run git__remotes__path https
  assert_success
  assert_output "group/sub/repo"
}

@test "git__remotes__path: fails for a URL that names a host alone" {
  git_w remote add bare https://gitlab.example.com

  run git__remotes__path bare
  assert_failure
  assert_output ""
}

@test "git__remotes__has_ref: true for a ref the remote holds, false for one it lacks" {
  git_w remote add origin "$REMOTE"
  git_w push -q origin main

  run git__remotes__has_ref origin refs/heads/main
  assert_success
  assert_output "true"

  run git__remotes__has_ref origin refs/notes/nowhere
  assert_success
  assert_output "false"
}

@test "git__remotes__has_ref: fails for a remote that cannot be asked" {
  git_w remote add gone "$TMPROOT/nowhere.git"

  run git__remotes__has_ref gone refs/heads/main
  assert_failure
}

@test "git__remotes__fetch_ref: brings the remote's ref into the clone under the same name" {
  git_w remote add origin "$REMOTE"
  git -C "$WORK" -c user.email=t@t -c user.name=t notes --ref under-test add -m x HEAD
  git_w push -q origin refs/notes/under-test
  git_w update-ref -d refs/notes/under-test

  run git__remotes__fetch_ref origin refs/notes/under-test
  assert_success
  assert_equal "$(git_w notes --ref under-test show HEAD)" x
}

@test "git__remotes__fetch_ref: fails for a ref the remote lacks" {
  git_w remote add origin "$REMOTE"

  run git__remotes__fetch_ref origin refs/notes/nowhere
  assert_failure
}

@test "git__remotes__push_expecting: lands a ref the remote lacks when none is expected, refuses a second push expecting none, and lands one expecting the first" {
  git_w remote add origin "$REMOTE"
  first="$(git_w rev-parse HEAD~1)"
  second="$(git_w rev-parse HEAD)"

  run git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$first"
  assert_success
  assert_output true
  assert_equal "$(git -C "$REMOTE" rev-parse refs/scheduler/lease/landing)" "$first"

  run git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$second"
  assert_success
  assert_output false
  assert_equal "$(git -C "$REMOTE" rev-parse refs/scheduler/lease/landing)" "$first"

  run git__remotes__push_expecting origin refs/scheduler/lease/landing "$first" "$second"
  assert_success
  assert_output true
  assert_equal "$(git -C "$REMOTE" rev-parse refs/scheduler/lease/landing)" "$second"
}

@test "git__remotes__push_expecting: fails for a remote that cannot be asked" {
  git_w remote add gone "$TMPROOT/nowhere.git"

  run git__remotes__push_expecting gone refs/scheduler/lease/landing '' "$(git_w rev-parse HEAD)"
  assert_failure
}

@test "git__remotes__push_atomic_expecting: lands every refspec while the remote holds the expected ref, and none once it does not" {
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
  lease="$(git_w rev-parse HEAD~1)"
  git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$lease" >/dev/null
  git_w commit -q --allow-empty -m work

  run git__remotes__push_atomic_expecting origin refs/scheduler/lease/landing "$lease" HEAD:refs/heads/main
  assert_success
  assert_output true
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/main)" "$(git_w rev-parse HEAD)"

  git_w commit -q --allow-empty -m more
  run git__remotes__push_atomic_expecting origin refs/scheduler/lease/landing "$(git_w rev-parse HEAD)" HEAD:refs/heads/main
  assert_success
  assert_output false
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/main)" "$(git_w rev-parse HEAD~1)"
  assert_equal "$(git -C "$REMOTE" rev-parse refs/scheduler/lease/landing)" "$lease"
}

@test "git__remotes__push_leased: lands every write while the remote holds each ref where the caller read it" {
  local lease head rebased
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
  git_w checkout -q -b feat
  git_w commit -q --allow-empty -m feat
  git_w push -q origin feat
  head="$(git_w rev-parse feat)"
  lease="$(git_w rev-parse main)"
  git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$lease" >/dev/null
  git_w commit -q --allow-empty --amend -m rebased
  rebased="$(git_w rev-parse feat)"

  @obj ref '.ref' refs/scheduler/lease/landing '.expected' "$lease" '.commit' "$lease"
  @obj first '.ref' refs/heads/feat '.expected' "$head" '.commit' "$rebased"
  @arr value \
    "$ref" \
    "$first"
  run git__remotes__push_leased origin "$value"
  assert_success
  assert_output true
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/feat)" "$rebased"
}

@test "git__remotes__push_leased: a head that moved under the caller refuses the whole push" {
  local lease head
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
  git_w checkout -q -b feat
  git_w commit -q --allow-empty -m feat
  git_w push -q origin feat
  head="$(git_w rev-parse feat)"
  lease="$(git_w rev-parse main)"
  git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$lease" >/dev/null
  git_w commit -q --allow-empty -m "the author pushed"
  git_w push -q origin feat
  git_w commit -q --allow-empty -m "the tick rebased"

  @obj ref '.ref' refs/scheduler/lease/landing '.expected' "$lease" '.commit' "$lease"
  @obj first '.ref' refs/heads/feat '.expected' "$head" '.commit' "$(git_w rev-parse feat)"
  @arr value \
    "$ref" \
    "$first"
  run git__remotes__push_leased origin "$value"
  assert_success
  assert_output false
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/feat)" "$(git_w rev-parse feat~1)"
}

@test "git__remotes__push_leased: a lease another tick took refuses the writes beside it" {
  local lease taken head
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
  git_w checkout -q -b feat
  git_w commit -q --allow-empty -m feat
  git_w push -q origin feat
  head="$(git_w rev-parse feat)"
  lease="$(git_w rev-parse main)"
  taken="$(git_w rev-parse main~1)"
  git__remotes__push_expecting origin refs/scheduler/lease/landing '' "$taken" >/dev/null
  git_w commit -q --allow-empty --amend -m rebased

  @obj ref '.ref' refs/scheduler/lease/landing '.expected' "$lease" '.commit' "$lease"
  @obj first '.ref' refs/heads/feat '.expected' "$head" '.commit' "$(git_w rev-parse feat)"
  @arr value \
    "$ref" \
    "$first"
  run git__remotes__push_leased origin "$value"
  assert_success
  assert_output false
  assert_equal "$(git -C "$REMOTE" rev-parse refs/heads/feat)" "$head"
  assert_equal "$(git -C "$REMOTE" rev-parse refs/scheduler/lease/landing)" "$taken"
}

@test "git__remotes__push_leased: fails for a remote that cannot be asked" {
  git_w remote add gone "$TMPROOT/nowhere.git"

  @obj ref '.ref' refs/heads/feat '.expected' '' '.commit' "$(git_w rev-parse HEAD)"
  @arr list \
    "$ref"
  run git__remotes__push_leased gone "$list"
  assert_failure
}

@test "git__remotes__fetch_tags: brings every tag the remote holds into the clone" {
  git_w remote add origin "$REMOTE"
  git_w push -q origin main
  git clone -q "$REMOTE" "$TMPROOT/other"
  git -C "$TMPROOT/other" -c tag.gpgSign=false tag 1.1.0-1.dev
  git -C "$TMPROOT/other" push -q origin refs/tags/1.1.0-1.dev

  run git__remotes__fetch_tags origin
  assert_success
  assert_equal "$(git_w tag -l 1.1.0-1.dev)" 1.1.0-1.dev

  run git__remotes__fetch_tags nowhere
  assert_failure
}

@test "git__remotes__ensure_history_since: a shallow clone's history reaches back to the date, and a full clone is left as it is" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  for n in one two three; do
    printf '%s\n' "$n" > "$SEED/$n"
    git -C "$SEED" add "$n"
    git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m "$n"
  done
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/shallow" rev-list --count HEAD)" "1"

  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__remotes__ensure_history_since 1970-01-01T00:00:00Z
  assert_success
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/shallow" rev-list --count HEAD)" "3"

  GIT_REPO="$SEED" run git__remotes__ensure_history_since 1970-01-01T00:00:00Z
  assert_success
  assert_equal "$(git -C "$SEED" rev-list --count HEAD)" "3"
}

# A commit in <repo> dated <days> days ago, with <name> as its file and message.
commit_days_ago() {
  printf '%s\n' "$3" > "$1/$3"
  git -C "$1" add "$3"
  GIT_COMMITTER_DATE="$(date -u -d "-$2 days" +%Y-%m-%dT%H:%M:%SZ)" \
    git -C "$1" -c user.email=t@t -c user.name=t -c commit.gpgSign=false commit -q -m "$3"
}

@test "git__remotes__ensure_history_since: fetches older commits until git__history_reaches prints true when the history is younger than the date" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  commit_days_ago "$SEED" 30 thirty
  commit_days_ago "$SEED" 20 twenty
  commit_days_ago "$SEED" 0 today
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"
  CUTOFF="$(date -u -d '-7 days' +%Y-%m-%dT%H:%M:%SZ)"
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches "$CUTOFF"
  assert_output "false"

  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__remotes__ensure_history_since "$CUTOFF"
  assert_success
  assert [ "$(git -C "$BATS_TEST_TMPDIR/shallow" rev-list --count HEAD)" -ge 2 ]
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches "$CUTOFF"
  assert_output "true"
}

@test "git__remotes__ensure_history_since: fetches past a merge after the date with an older parent, so the commits behind it are on the walk" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  commit_days_ago "$SEED" 30 base
  git -C "$SEED" checkout -q -b topic
  commit_days_ago "$SEED" 1 topic-one
  commit_days_ago "$SEED" 1 topic-two
  git -C "$SEED" checkout -q trunk
  GIT_COMMITTER_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    git -C "$SEED" -c user.email=t@t -c user.name=t -c commit.gpgSign=false merge -q --no-ff -m merge topic
  TOPIC="$(git -C "$SEED" rev-parse topic)"
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"
  CUTOFF="$(date -u -d '-7 days' +%Y-%m-%dT%H:%M:%SZ)"
  refute git -C "$BATS_TEST_TMPDIR/shallow" merge-base --is-ancestor "$TOPIC" HEAD
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches "$CUTOFF"
  assert_output "false"

  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__remotes__ensure_history_since "$CUTOFF"
  assert_success
  assert git -C "$BATS_TEST_TMPDIR/shallow" merge-base --is-ancestor "$TOPIC" HEAD
  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__history_reaches "$CUTOFF"
  assert_output "true"
}

@test "git__remotes__fetch_older_commits: a shallow clone reaches that many more commits, and a full clone is left as it is" {
  SEED="$BATS_TEST_TMPDIR/seed"
  git init -q -b trunk "$SEED"
  commit_days_ago "$SEED" 3 one
  commit_days_ago "$SEED" 2 two
  commit_days_ago "$SEED" 1 three
  git init -q --bare -b trunk "$BATS_TEST_TMPDIR/origin.git"
  git -C "$SEED" push -q "$BATS_TEST_TMPDIR/origin.git" trunk
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/shallow"

  GIT_REPO="$BATS_TEST_TMPDIR/shallow" run git__remotes__fetch_older_commits origin HEAD 1
  assert_success
  assert_equal "$(git -C "$BATS_TEST_TMPDIR/shallow" rev-list --count HEAD)" "2"

  GIT_REPO="$SEED" run git__remotes__fetch_older_commits origin HEAD 1
  assert_failure
}
