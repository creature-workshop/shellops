#!/usr/bin/env bats
# Covers lib/releases/prepare.sh: releases__release_prepare's resilience to a moving
# default branch: the branch push then the tag push, the bounded retry loop, the
# resync-and-re-plan recovery, releases__plan_version's cached-vs-fresh resolution, the
# release commit naming the lock and the ecosystems' version files alone,
# the refusal to run off the default branch in CI, the record rewritten in
# place and pushed under a lease for a climb (ADR 000034), and the refusal to cut a
# promoted stable from a tip that no longer stands at the rc's tag.
#
# The loop tests stub the side-effecting helpers (releases__tip_state, the three arms,
# releases__push_release, resync_...) so the control flow runs in isolation; those
# overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/prepare.sh"

  TMPROOT="$(mktemp -d)"

  # releases__release_prepare runs as the default-branch job does, whatever the runner sets: in
  # CI, on the default branch, in no tag's pipeline. A case off the branch
  # overrides CI_COMMIT_BRANCH; one in a tag's pipeline sets CI_COMMIT_TAG.
  export CI="true"
  export CI_DEFAULT_BRANCH="main"
  export CI_COMMIT_BRANCH="$CI_DEFAULT_BRANCH"
  unset CI_COMMIT_TAG
}

teardown() {
  rm -rf "$TMPROOT"
}

# Build a bare "origin" with a single commit on main and a working clone of it.
# The origin takes push options, as a forge does, and records each push's
# options per ref in its push-options.log (see helpers/record-push-options.pre-receive).
make_origin_and_clone() {
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"

  git init -q --bare -b main "$ORIGIN"
  git -C "$ORIGIN" config receive.advertisePushOptions true
  install -m 755 "$TEST_DIR/helpers/record-push-options.pre-receive" "$ORIGIN/hooks/pre-receive"
  git init -q -b main "$WORK"
  git -C "$WORK" config user.name test
  git -C "$WORK" config user.email test@example.com
  git -C "$WORK" commit -q --allow-empty -m "init"
  git -C "$WORK" remote add origin "$ORIGIN"
  git -C "$WORK" push -q -u origin main
  export GIT_REPO="$WORK"
}

# Advance origin/main from an independent clone, simulating a concurrent merge
# that lands while our pipeline runs.
advance_origin() {
  OTHER="$TMPROOT/other"
  git clone -q "$ORIGIN" "$OTHER"
  git -C "$OTHER" config user.name other
  git -C "$OTHER" config user.email other@example.com
  git -C "$OTHER" commit -q --allow-empty -m "concurrent merge"
  git -C "$OTHER" push -q origin main
}

# Give the working clone the tracked tree a release syncs: the project
# manifest, a cargo workspace, and the lockfile beside it.
make_release_tree() {
  make_origin_and_clone
  mkdir -p "$WORK/engine"
  self__lock__set_record latest 1.2.2 "$WORK"
  printf '[workspace]\nmembers = []\n' > "$WORK/engine/Cargo.toml"
  : > "$WORK/engine/Cargo.lock"
  git -C "$WORK" add -A
  git -C "$WORK" commit -q -m "release tree"
}

# The ecosystems as a release reads them: a cargo workspace whose sync writes
# the workspace manifest and its lockfile, with nothing to sync here.
stub_crate_ecosystem() {
  ecosystems__sync_version() { :; }
  ecosystems__version_files() { @arr engine/Cargo.lock "$WORK/engine/Cargo.toml"; }
}

# Stage a local release commit + tag for $1 on top of the working clone's tip.
stage_bump() {
  git -C "$WORK" commit -q --allow-empty -m "chore: release ${1}"
  git -C "$WORK" tag -a "${1}" -m "${1}"
}

# The forge as prepare reads it: the reviews merged since the last tag, and
# nothing else it would have to ask for.
stub_forge_reads() {
  releases__sync_forge_labels() { :; }
  releases__release_refs() { echo "!12, !15"; }
}

# A repository with a manifest and a lock that sync-manifest can update, as
# its origin's tip. PROJ points at it so the manifest and lock reads resolve
# there.
make_manifest_tree() {
  make_origin_and_clone
  write_manifest_at 1.2.2
  git -C "$WORK" add manifest.json .ops/lock
  git -C "$WORK" commit -q -m "manifest"
  git -C "$WORK" push -q origin main
  export PROJ="$WORK"
}

# A manifest the schema accepts, declaring the crate at $2 (none when empty),
# and a lock recording version $1: the manifest fixture with those fields
# replaced. The repository releases per merge (ADR 000029),
# so the clean versions these cases plan are nobody's promotion and the rc
# gate has no say in them; the gate's own cases build a dev-channel tree
# instead.
write_manifest_at() {
  jq --arg crate "${2:-}" \
    '."default-channel" = "stable" | if $crate == "" then . else .ecosystems = {cargo: {path: $crate, workspace: true}} end' \
    "$SHELLOPS_DIR/lib/manifest/manifest.fixture.json" > "$WORK/manifest.json"
  write_record_at "$1"
}

# A lock recording version $1 as latest and stable alike.
write_record_at() {
  self__lock__set_record latest "$1" "$WORK"
  self__lock__set_record stable "$1" "$WORK"
}

# A repository whose merges plan a dev prerelease (ADR 000029), so a clean
# version is one a promotion earned: the tip records the rc 1.2.3-rc.1, the
# rc's tag is on the commit that recorded it, and the promotion's own empty
# commit sits on top of that tag leaving the tree where it was.
make_promoted_rc_tree() {
  make_manifest_tree
  jq 'del(."default-channel")' "$WORK/manifest.json" > "$WORK/manifest.next"
  mv "$WORK/manifest.next" "$WORK/manifest.json"
  self__lock__set_record latest 1.2.3-rc.1 "$WORK"
  git -C "$WORK" add manifest.json .ops/lock
  git -C "$WORK" commit -q -m "chore: release 1.2.3-rc.1"
  git -C "$WORK" tag -a 1.2.3-rc.1 -m 1.2.3-rc.1
  git -C "$WORK" commit -q --allow-empty -m "promote: 1.2.3"
}

# Land a merge on top of the promotion, so the tip holds what the rc's tag
# never did.
advance_past_the_rc() {
  echo "landed since" > "$WORK/changed.txt"
  git -C "$WORK" add changed.txt
  git -C "$WORK" commit -q -m "feat: landed since the rc"
}

@test "releases__push_release: a fast-forward push lands the bump commit and the tag on origin" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  local bump
  bump="$(git rev-parse HEAD)"

  run releases__push_release 1.2.3
  assert_success

  run git ls-remote --tags "$ORIGIN" "refs/tags/1.2.3"
  assert_output --partial "refs/tags/1.2.3"

  run git ls-remote --heads "$ORIGIN" main
  assert_output --partial "$bump"
}

@test "releases__push_release: the branch push asks the forge to run nothing, the tag push asks for nothing" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3

  run releases__push_release 1.2.3
  assert_success

  run cat "$ORIGIN/push-options.log"
  assert_line "refs/heads/main ci.skip"
  assert_line "refs/tags/1.2.3"
}

@test "releases__push_release: a tag push that fails after the commit landed returns non-zero and leaves no tag" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  local bump
  bump="$(git rev-parse HEAD)"
  releases__push_release_tag() { return 1; }

  run releases__push_release 1.2.3
  assert_failure

  run git ls-remote --heads "$ORIGIN" main
  assert_output --partial "$bump"

  run git ls-remote --tags "$ORIGIN" "refs/tags/1.2.3"
  assert_output ""
}

@test "releases__push_release: a rejected branch update pushes neither the commit nor the tag (no orphan tag)" {
  make_origin_and_clone
  advance_origin            # origin/main now ahead of the working clone
  cd "$WORK"
  stage_bump 1.2.3

  run releases__push_release 1.2.3
  assert_failure

  # The tag pushes only after the branch push lands: it must not be there on its own.
  run git ls-remote --tags "$ORIGIN" "refs/tags/1.2.3"
  assert_output ""
}

@test "releases__release_files: with no ecosystem declared, the lock alone" {
  ecosystems__version_files() { @arr; }
  run releases__release_files
  assert_success
  assert_output "$(@arr .ops/lock)"
}


@test "releases__release_files: the lock, then every version file the ecosystems name" {
  make_release_tree
  cd "$WORK"
  stub_crate_ecosystem

  run releases__release_files
  assert_success
  assert_output "$(@arr .ops/lock engine/Cargo.lock "$WORK/engine/Cargo.toml")"
}

@test "releases__commit_release: commits the synced files alone and leaves the job's untracked tree out" {
  make_release_tree
  cd "$WORK"
  stub_crate_ecosystem
  stub_forge_reads
  # What the sync wrote...
  self__lock__set_record latest 1.2.3 "$WORK"
  printf '[workspace]\nmembers = []\n\n[workspace.package]\nversion = "1.2.3"\n' > engine/Cargo.toml
  echo 'version = 4' > engine/Cargo.lock
  # ...and what the job left behind: the toolchain it provisioned, and output.
  mkdir -p .rustup/toolchains/stable/bin
  : > .rustup/toolchains/stable/bin/cargo
  : > stray.log

  run releases__commit_release 1.2.3
  assert_success

  run git show --name-only --format= HEAD
  assert_output ".ops/lock
engine/Cargo.lock
engine/Cargo.toml"

  run releases__tag_tip 1.2.3
  assert_success
  run git tag -l 1.2.3
  assert_output "1.2.3"

  run git log -1 --format=%s
  assert_output "chore: release 1.2.3 (!12, !15)"

  run git status --porcelain
  assert_output "?? .rustup/
?? stray.log"
}

@test "releases__resync_onto_default_branch: drops the local tag+commit, resets onto the moved tip, and re-plans" {
  make_origin_and_clone
  advance_origin
  cd "$WORK"
  stage_bump 1.2.3
  local expected_tip
  expected_tip="$(git -C "$OTHER" rev-parse HEAD)"

  # Stub the re-plan edge so we exercise the git recovery, not cli/plan-version.
  releases__plan_version() { echo "1.2.4"; }

  run --separate-stderr releases__resync_onto_default_branch 1.2.3
  assert_success
  assert_output "1.2.4"

  run git -C "$WORK" tag -l "1.2.3"
  assert_output ""

  run git -C "$WORK" rev-parse HEAD
  assert_output "$expected_tip"
}

@test "releases__cut_release: retries onto the new tip after a rejected push, then succeeds" {
  export RELEASE_PUSH_ATTEMPTS=5
  releases__tip_state() { echo unreleased; }
  releases__cut_fresh_release() { : ; }
  # First push is rejected, the next succeeds (disk latch survives the subshell).
  releases__push_release() {
    if [ -e "$TMPROOT/pushed-once" ]; then return 0; fi
    : > "$TMPROOT/pushed-once"
    return 1
  }
  releases__resync_onto_default_branch() { echo "resynced" >&2; echo "1.2.3"; }

  run releases__cut_release 1.2.3
  assert_success
  assert_output --partial "Push rejected"
  assert_output --partial "resynced"
}

@test "releases__cut_release: gives up after RELEASE_PUSH_ATTEMPTS rejected pushes" {
  export RELEASE_PUSH_ATTEMPTS=3
  releases__tip_state() { echo unreleased; }
  releases__cut_fresh_release() { : ; }
  releases__push_release() { return 1; }            # always rejected
  releases__resync_onto_default_branch() { echo "1.2.3"; }

  run releases__cut_release 1.2.3
  assert_failure
  assert_output --partial "after 3 attempts"
}

@test "releases__cut_release: stops cleanly when a concurrent run already cut the version" {
  export RELEASE_PUSH_ATTEMPTS=5
  releases__tip_state() { echo unreleased; }
  releases__cut_fresh_release() { : ; }
  releases__push_release() { return 1; }            # first push rejected
  releases__resync_onto_default_branch() { echo ""; }   # re-plan finds nothing to cut

  run releases__cut_release 1.2.3
  assert_success
  assert_output --partial "concurrent release already cut"
}

@test "releases__cut_release: a tagged version is skipped before any arm or push runs" {
  export RELEASE_PUSH_ATTEMPTS=5
  releases__tip_state() { echo tagged; }
  releases__cut_fresh_release() { echo "RELEASE-RAN" >&2; }
  releases__tag_recorded_tip() { echo "TAG-RAN" >&2; }
  releases__push_release() { echo "PUSH-RAN" >&2; return 0; }

  run releases__cut_release 1.2.3
  assert_success
  assert_output --partial "Tag already exists"
  refute_output --partial "RELEASE-RAN"
  refute_output --partial "TAG-RAN"
  refute_output --partial "PUSH-RAN"
}

@test "releases__cut_release: a recorded tip takes the tag arm, not the release arm" {
  export RELEASE_PUSH_ATTEMPTS=5
  releases__tip_state() { echo recorded; }
  releases__cut_fresh_release() { echo "RELEASE-RAN" >&2; }
  releases__tag_recorded_tip() { echo "TAG-RAN" >&2; }
  releases__push_release() { return 0; }

  run releases__cut_release 1.2.3
  assert_success
  assert_output --partial "TAG-RAN"
  refute_output --partial "RELEASE-RAN"
}

@test "releases__tip_state: tagged, recorded, or unreleased" {
  make_manifest_tree
  cd "$WORK"

  run releases__tip_state 1.2.3
  assert_output "unreleased"

  write_record_at 1.2.3
  git add .ops/lock
  git commit -q -m "chore: release 1.2.3"
  run releases__tip_state 1.2.3
  assert_output "recorded"

  git tag -a v1.2.3 -m v1.2.3
  run releases__tip_state 1.2.3
  assert_output "tagged"
}

# Build a fake SHELLOPS_DIR whose cli/plan-version and cli/git-bump are stubs:
# plan-version always prints 9.9.9, and git-bump echoes its --from-plan value
# so we can see which version drove it.
make_fake_cli() {
  FAKE="$TMPROOT/fake"
  mkdir -p "$FAKE/cli"
  cat > "$FAKE/cli/plan-version" <<'EOF'
#!/usr/bin/env bash
echo "9.9.9"
EOF
  cat > "$FAKE/cli/git-bump" <<'EOF'
#!/usr/bin/env bash
# args: --dry-run --from-plan <version>
echo "$3"
EOF
  chmod +x "$FAKE/cli/plan-version" "$FAKE/cli/git-bump"
}

@test "releases__plan_version: in CI the first pass trusts PLANNED_VERSION" {
  make_fake_cli
  SHELLOPS_DIR="$FAKE" CI=1 PLANNED_VERSION="1.0.0" RELEASE_BUMP=auto \
    run releases__plan_version
  assert_success
  assert_output "1.0.0"
}

@test "releases__plan_version: fresh re-plans inline instead of trusting PLANNED_VERSION" {
  make_fake_cli
  SHELLOPS_DIR="$FAKE" CI=1 PLANNED_VERSION="1.0.0" RELEASE_BUMP=auto \
    run releases__plan_version fresh
  assert_success
  assert_output "9.9.9"
}

@test "releases__release_prepare: a repository without a crate records the lock alone and tags it" {
  make_manifest_tree
  cd "$WORK"
  stub_forge_reads
  releases__plan_version() { echo "1.2.3"; }

  run releases__release_prepare
  assert_success
  assert_output --partial "Releasing 1.2.3"

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "chore: release 1.2.3 (!12, !15)"
  run git -C "$ORIGIN" show --name-only --format= main
  assert_output ".ops/lock"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
  run self__lock__record latest "$WORK"
  assert_output "1.2.3"
}

@test "releases__release_prepare: a crate at a non-default path is synced into the same commit" {
  make_manifest_tree
  write_manifest_at 1.2.2 backend/Cargo.toml
  mkdir -p "$WORK/backend"
  printf 'version = "1.2.2"\n' > "$WORK/backend/Cargo.toml"
  : > "$WORK/backend/Cargo.lock"
  git -C "$WORK" add backend
  git -C "$WORK" commit -q -m "crate"
  git -C "$WORK" push -q origin main
  cd "$WORK"
  stub_forge_reads
  releases__plan_version() { echo "1.2.3"; }
  # The declared ecosystem, reached by id: cargo writes its crate.
  cargo_sync_version() {
    printf 'version = "%s"\n' "$1" > backend/Cargo.toml
    echo "synced" > backend/Cargo.lock
  }
  cargo_version_files() { @arr backend/Cargo.lock backend/Cargo.toml; }

  run releases__release_prepare
  assert_success

  run git -C "$ORIGIN" show --name-only --format= main
  assert_output ".ops/lock
backend/Cargo.lock
backend/Cargo.toml"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
}

@test "releases__release_prepare: a tip that already records the version is tagged without a new commit" {
  make_manifest_tree
  write_record_at 1.2.3
  git -C "$WORK" add .ops/lock
  git -C "$WORK" commit -q -m "chore: release 1.2.3"
  git -C "$WORK" push -q origin main
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  stub_forge_reads
  releases__plan_version() { echo "1.2.3"; }

  run releases__release_prepare
  assert_success
  assert_output --partial "already records 1.2.3"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
}

@test "releases__release_prepare: a version that is already tagged is a clean no-op" {
  make_manifest_tree
  git -C "$WORK" tag -a v1.2.3 -m v1.2.3
  git -C "$WORK" push -q origin v1.2.3
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  stub_forge_reads
  releases__plan_version() { echo "1.2.3"; }

  run releases__release_prepare
  assert_success
  assert_output --partial "Tag already exists for 1.2.3"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l
  assert_output "v1.2.3"
}

@test "releases__release_prepare: off the default branch in CI it refuses before touching anything" {
  make_manifest_tree
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  releases__plan_version() { echo "1.2.3"; }

  CI_COMMIT_BRANCH="feat/topic" run releases__release_prepare
  assert_failure
  assert_output --partial "refusing to run off the default branch"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l
  assert_output ""
}

@test "releases__stable_is_promoted: a clean version where a merge plans a dev prerelease, and nothing else" {
  make_promoted_rc_tree
  cd "$WORK"

  assert_equal "$(releases__stable_is_promoted 1.2.3)" "true"
  assert_equal "$(releases__stable_is_promoted 1.2.3-rc.1)" "false"
}

@test "releases__stable_is_promoted: a repository releasing per merge promotes nothing" {
  make_manifest_tree
  cd "$WORK"

  assert_equal "$(releases__stable_is_promoted 1.2.3)" "false"
}

@test "releases__tip_stands_at: the promotion's empty commit still holds the rc tag's tree" {
  make_promoted_rc_tree
  cd "$WORK"

  assert_equal "$(releases__tip_stands_at 1.2.3-rc.1)" "true"

  advance_past_the_rc
  assert_equal "$(releases__tip_stands_at 1.2.3-rc.1)" "false"
}

@test "releases__check_stable_earned_from_rc: a tip standing at the rc's tag earns the stable" {
  make_promoted_rc_tree
  cd "$WORK"

  run releases__check_stable_earned_from_rc 1.2.3
  assert_success
}

@test "releases__check_stable_earned_from_rc: a prerelease is not the promoted stable, so nothing is checked" {
  make_promoted_rc_tree
  cd "$WORK"
  advance_past_the_rc

  run releases__check_stable_earned_from_rc 1.2.4-dev.1
  assert_success
}

@test "releases__check_stable_earned_from_rc: a tip that moved past the rc is refused, naming the tag and HEAD" {
  make_promoted_rc_tree
  cd "$WORK"
  advance_past_the_rc
  local head
  head="$(git -C "$WORK" rev-parse HEAD)"

  run releases__check_stable_earned_from_rc 1.2.3
  assert_failure
  assert_output --partial "refusing to cut 1.2.3"
  assert_output --partial "HEAD ($head)"
  assert_output --partial "does not stand at the 1.2.3-rc.1 tag"
  assert_output --partial "Promote to rc again"
}

@test "releases__check_stable_earned_from_rc: an rc no tag records is refused" {
  make_promoted_rc_tree
  cd "$WORK"
  git -C "$WORK" tag -d 1.2.3-rc.1

  run releases__check_stable_earned_from_rc 1.2.3
  assert_failure
  assert_output --partial "no tag records 1.2.3-rc.1"
}

@test "releases__release_prepare: a promoted stable off the rc's tag is refused before anything is committed or tagged" {
  make_promoted_rc_tree
  cd "$WORK"
  advance_past_the_rc
  stub_forge_reads
  releases__plan_version() { echo "1.2.3"; }
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"

  run releases__release_prepare
  assert_failure
  assert_output --partial "does not stand at the 1.2.3-rc.1 tag"

  run git -C "$WORK" rev-parse HEAD
  assert_output "$tip"
  run git -C "$WORK" tag -l 1.2.3
  assert_output ""
}

@test "releases__prepare__commit_subject: names the reviews the release covers, or just the version" {
  releases__release_refs() { echo "!12, !15"; }
  run releases__prepare__commit_subject 1.2.3
  assert_output "chore: release 1.2.3 (!12, !15)"

  releases__release_refs() { :; }
  run releases__prepare__commit_subject 1.2.3
  assert_output "chore: release 1.2.3"
}

@test "releases__release_commit_message: the subject, then the trailer that marks the record" {
  releases__release_refs() { echo "!12, !15"; }
  run releases__release_commit_message 1.2.3
  assert_output "chore: release 1.2.3 (!12, !15)

Release-Record: 1.2.3"
}

@test "releases__release_refs: bounds the window at the tag the trunk reaches, not a record off it" {
  import "$SHELLOPS_DIR/lib/releases/fixtures.sh"
  releases__fixture_attempt_repo "$TMPROOT/attempt" 1.2.0-dev.9 1.2.0-rc.1 >/dev/null
  cd "$TMPROOT/attempt" || return
  export GIT_REPO="$TMPROOT/attempt"
  forge__default_branch() { echo "main"; }
  forge__merged_reviews_since() {
    printf '%s\n' "$1" > "$TMPROOT/since"
    @arr
  }

  run releases__release_refs
  assert_success
  assert_equal "$(cat "$TMPROOT/since")" "2026-01-01T00:01:00+00:00"
}

@test "releases__release_refs: spells each review merged since the last tag the forge's way" {
  versions__nearest_tag_date() { echo "2026-01-01T00:00:00Z"; }
  forge__default_branch() { echo "main"; }
  forge__merged_reviews_since() {
    @arr "$(@obj '.iid' 12 '.merged_at' 'x')" "$(@obj '.iid' 15 '.merged_at' 'y')"
  }

  run releases__release_refs
  assert_output "!12, !15"
}


@test "releases__prepare__amend: rewrites the record in place with the synced files alone, on the same parent" {
  make_release_tree
  cd "$WORK"
  stub_crate_ecosystem
  stub_forge_reads
  self__lock__set_record latest 1.2.3 "$WORK"
  run releases__commit_release 1.2.3
  assert_success
  local parent
  parent="$(git rev-parse HEAD~1)"
  # What the next rung's sync wrote, and what the job left behind.
  self__lock__set_record latest 1.2.3-rc.1 "$WORK"
  : > stray.log

  run releases__prepare__amend 1.2.3-rc.1
  assert_success
  assert_equal "$(git rev-parse HEAD~1)" "$parent"
  assert_equal "$(git log -1 --format=%s)" "chore: release 1.2.3-rc.1 (!12, !15)"
  run git show --name-only --format= HEAD
  assert_output ".ops/lock"
  run git status --porcelain --untracked-files=all
  assert_output "?? stray.log"
}

@test "releases__prepare__push_rewrite: a leased push moves origin's tip over the record it stood at" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  run releases__push_release 1.2.3
  assert_success
  local previous
  previous="$(git rev-parse HEAD)"
  git commit -q --amend --allow-empty -m "chore: release 1.2.3-rc.1"

  run releases__prepare__push_rewrite "$previous"
  assert_success
  run git ls-remote --heads "$ORIGIN" main
  assert_output --partial "$(git rev-parse HEAD)"
  run cat "$ORIGIN/push-options.log"
  assert_line "refs/heads/main ci.skip"
}

@test "releases__prepare__push_rewrite: a lease a merge broke is refused, and the merge stays on origin" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  run releases__push_release 1.2.3
  assert_success
  local previous
  previous="$(git rev-parse HEAD)"
  advance_origin
  local landed
  landed="$(git -C "$ORIGIN" rev-parse main)"
  git commit -q --amend --allow-empty -m "chore: release 1.2.3-rc.1"

  run releases__prepare__push_rewrite "$previous"
  assert_failure
  run git ls-remote --heads "$ORIGIN" main
  assert_output --partial "$landed"
}

@test "releases__release_recorded_tag: the tag the pipeline runs for, when it names a version" {
  make_manifest_tree
  cd "$WORK"

  CI_COMMIT_TAG=0.67.0-4.dev run releases__release_recorded_tag
  assert_success
  assert_output "0.67.0-4.dev"
}

@test "releases__release_recorded_tag: the version tag on HEAD, in no tag's pipeline, whatever the manifest holds" {
  make_manifest_tree
  cd "$WORK"
  git -c tag.gpgSign=false tag 0.67.0-4.dev

  run releases__release_recorded_tag
  assert_success
  assert_output "0.67.0-4.dev"

  CI_COMMIT_TAG=nightly run releases__release_recorded_tag
  assert_output "0.67.0-4.dev"
}

@test "releases__release_recorded_tag: the tag recording the lock's version when HEAD carries none, and a refusal when no tag does" {
  make_manifest_tree
  cd "$WORK"
  git -c tag.gpgSign=false tag v1.2.2 HEAD~1

  run releases__release_recorded_tag
  assert_success
  assert_output "v1.2.2"

  git -c tag.gpgSign=false tag -d v1.2.2
  run releases__release_recorded_tag
  assert_failure
  assert_output --partial "no tag records the lock's latest version (1.2.2)"
}

@test "releases__release_prepare: a trunk writing the counter format is tagged by the landing job, nothing planned or committed" {
  make_manifest_tree
  cd "$WORK"
  jq '."version-format" = "counter" | del(."default-channel")' manifest.json > manifest.next
  mv manifest.next manifest.json
  self__lock__set_record latest 0.67.0-dev "$WORK"
  git commit -q -am "the trunk's name"
  git push -q origin main
  __manifest__API_CACHE="$(@obj)"
  releases__sync_forge_labels() { :; }
  releases__plan_version() { echo "PLANNED" >&2; echo 1.2.3; }
  releases__release_land() { echo "LANDED" >&2; echo 0.67.0-1.dev; }

  run releases__release_prepare
  assert_success
  assert_output --partial "LANDED"
  refute_output --partial "PLANNED"
  assert_equal "$(git rev-list --count origin/main)" "$(git rev-list --count main)"
}
