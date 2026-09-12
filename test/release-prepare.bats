#!/usr/bin/env bats
# Covers `action release` prepare's resilience to a moving default branch:
# the atomic branch+tag push, the bounded retry loop, the resync-and-re-plan
# recovery, plan_version's cached-vs-fresh resolution, the bump commit naming
# only the files the sync wrote, and the refusal to run off the default branch
# in CI.
#
# The loop tests stub the side-effecting helpers (tip_state, the three arms,
# push_release, resync_...) so the control flow runs in isolation; those
# overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/release"

  TMPROOT="$(mktemp -d)"

  # prepare runs as the default-branch job does, whatever the runner sets: in
  # CI, on the default branch. A case off the branch overrides CI_COMMIT_BRANCH.
  export CI="true"
  export CI_DEFAULT_BRANCH="main"
  export CI_COMMIT_BRANCH="$CI_DEFAULT_BRANCH"
}

teardown() {
  rm -rf "$TMPROOT"
}

# Build a bare "origin" with a single commit on main and a working clone of it.
make_origin_and_clone() {
  ORIGIN="$TMPROOT/origin.git"
  WORK="$TMPROOT/work"

  git init -q --bare -b main "$ORIGIN"
  git init -q -b main "$WORK"
  git -C "$WORK" config user.name test
  git -C "$WORK" config user.email test@example.com
  git -C "$WORK" commit -q --allow-empty -m "init"
  git -C "$WORK" remote add origin "$ORIGIN"
  git -C "$WORK" push -q -u origin main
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
  echo '{"latest":"1.2.2"}' > "$WORK/manifest.json"
  printf '[workspace]\nmembers = []\n' > "$WORK/engine/Cargo.toml"
  : > "$WORK/engine/Cargo.lock"
  git -C "$WORK" add -A
  git -C "$WORK" commit -q -m "release tree"
}

# Stand in for the cargo lib, which needs a cargo binary to list the manifests
# a workspace sync writes: here that is the workspace manifest alone. The
# listing path activates cargo in-process first; that is a no-op here.
stub_cargo_sync_manifests() {
  rust_prepare_cargo() { :; }
  cargo_workspace_sync_manifests() { @arr "$WORK/engine/Cargo.toml"; }
}

# Stage a local release commit + tag for $1 on top of the working clone's tip.
stage_bump() {
  git -C "$WORK" commit -q --allow-empty -m "chore: release ${1} [skip ci]"
  git -C "$WORK" tag -a "${1}" -m "${1}"
}

# The forge as prepare reads it: the reviews merged since the last tag, and
# nothing else it would have to ask for.
stub_forge_reads() {
  sync_forge_labels() { :; }
  release_refs() { echo "!12, !15"; }
}

# A repository with a manifest that sync-manifest can update, as its origin's
# tip. PROJ points at it so the manifest reads resolve there.
make_manifest_tree() {
  make_origin_and_clone
  write_manifest_at 1.2.2 3
  git -C "$WORK" add manifest.json
  git -C "$WORK" commit -q -m "manifest"
  git -C "$WORK" push -q origin main
  export PROJ="$WORK"
  # The manifest reader bound its file at import; point it at this tree.
  __manifest_api_file="$WORK/manifest.json"
}

# A manifest the schema accepts, recording version $1 as its $2nd release and
# declaring the crate at $3 (none when empty): shellops's own with those
# fields replaced.
write_manifest_at() {
  jq --arg v "$1" --argjson n "$2" --arg crate "${3:-}" \
    '.latest = $v | .stable = $v | .releases = $n | if $crate == "" then del(.ecosystems) else .ecosystems = {cargo: {path: $crate, workspace: true}} end' \
    "$SHELLOPS_DIR/manifest.json" > "$WORK/manifest.json"
}

# The manifest reads a crate-bearing unit test needs, without a tree.
stub_manifest_crate() {
  export STUB_CRATE="$1"
  manifest_get() {
    case "$1" in
      cargo_declared) echo true ;;
      cargo_path) echo "$STUB_CRATE" ;;
      cargo_workspace) echo true ;;
    esac
  }
}

@test "push_release: a fast-forward push lands the bump commit and the tag on origin" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  local bump
  bump="$(git rev-parse HEAD)"

  run push_release 1.2.3
  assert_success

  run git ls-remote --tags "$ORIGIN" "refs/tags/1.2.3"
  assert_output --partial "refs/tags/1.2.3"

  run git ls-remote --heads "$ORIGIN" main
  assert_output --partial "$bump"
}

@test "push_release: a rejected branch update pushes neither the commit nor the tag (no orphan tag)" {
  make_origin_and_clone
  advance_origin            # origin/main now ahead of the working clone
  cd "$WORK"
  stage_bump 1.2.3

  run push_release 1.2.3
  assert_failure

  # The whole push is atomic: the tag must not have landed on its own.
  run git ls-remote --tags "$ORIGIN" "refs/tags/1.2.3"
  assert_output ""
}

@test "release_files: a repository without a crate names the project manifest alone" {
  manifest_get() { echo false; }
  run release_files
  assert_success
  assert_output "$(@arr manifest.json)"
}

@test "crate_manifests: activates cargo in this process before listing workspace manifests" {
  stub_manifest_crate engine/Cargo.toml
  CRATE_MANIFESTS_PREPARED=
  rust_prepare_cargo() { CRATE_MANIFESTS_PREPARED=1; }
  cargo_workspace_sync_manifests() {
    [ "$CRATE_MANIFESTS_PREPARED" = 1 ] || return 1
    @arr engine/Cargo.toml
  }

  run crate_manifests
  assert_success
  assert_output "$(@arr engine/Cargo.toml)"
}

@test "release_files: names the project manifest, the lockfile, and every synced Cargo.toml" {
  make_release_tree
  cd "$WORK"
  stub_cargo_sync_manifests
  stub_manifest_crate engine/Cargo.toml

  run release_files
  assert_success
  assert_output "$(@arr manifest.json engine/Cargo.lock "$WORK/engine/Cargo.toml")"
}

@test "commit_release: commits the synced files alone and leaves the job's untracked tree out" {
  make_release_tree
  cd "$WORK"
  stub_cargo_sync_manifests
  stub_forge_reads
  stub_manifest_crate engine/Cargo.toml
  # What the sync wrote...
  echo '{"latest":"1.2.3"}' > manifest.json
  printf '[workspace]\nmembers = []\n\n[workspace.package]\nversion = "1.2.3"\n' > engine/Cargo.toml
  echo 'version = 4' > engine/Cargo.lock
  # ...and what the job left behind: the toolchain it provisioned, and output.
  mkdir -p .rustup/toolchains/stable/bin
  : > .rustup/toolchains/stable/bin/cargo
  : > stray.log

  run commit_release 1.2.3
  assert_success

  run git show --name-only --format= HEAD
  assert_output "engine/Cargo.lock
engine/Cargo.toml
manifest.json"

  run tag_tip 1.2.3
  assert_success
  run git tag -l 1.2.3
  assert_output "1.2.3"

  run git log -1 --format=%s
  assert_output "chore: release 1.2.3 (!12, !15) [skip ci]"

  run git status --porcelain
  assert_output "?? .rustup/
?? stray.log"
}

@test "resync_onto_default_branch: drops the local tag+commit, resets onto the moved tip, and re-plans" {
  make_origin_and_clone
  advance_origin
  cd "$WORK"
  stage_bump 1.2.3
  local expected_tip
  expected_tip="$(git -C "$OTHER" rev-parse HEAD)"

  # Stub the re-plan edge so we exercise the git recovery, not cli/plan-version.
  plan_version() { echo "1.2.4"; }

  run --separate-stderr resync_onto_default_branch 1.2.3
  assert_success
  assert_output "1.2.4"

  run git -C "$WORK" tag -l "1.2.3"
  assert_output ""

  run git -C "$WORK" rev-parse HEAD
  assert_output "$expected_tip"
}

@test "cut_release: retries onto the new tip after a rejected push, then succeeds" {
  export RELEASE_PUSH_ATTEMPTS=5
  tip_state() { echo unreleased; }
  cut_fresh_release() { : ; }
  # First push is rejected, the next succeeds (disk latch survives the subshell).
  push_release() {
    if [ -e "$TMPROOT/pushed-once" ]; then return 0; fi
    : > "$TMPROOT/pushed-once"
    return 1
  }
  resync_onto_default_branch() { echo "resynced" >&2; echo "1.2.3"; }

  run cut_release 1.2.3
  assert_success
  assert_output --partial "Push rejected"
  assert_output --partial "resynced"
}

@test "cut_release: gives up after RELEASE_PUSH_ATTEMPTS rejected pushes" {
  export RELEASE_PUSH_ATTEMPTS=3
  tip_state() { echo unreleased; }
  cut_fresh_release() { : ; }
  push_release() { return 1; }            # always rejected
  resync_onto_default_branch() { echo "1.2.3"; }

  run cut_release 1.2.3
  assert_failure
  assert_output --partial "after 3 attempts"
}

@test "cut_release: stops cleanly when a concurrent run already cut the version" {
  export RELEASE_PUSH_ATTEMPTS=5
  tip_state() { echo unreleased; }
  cut_fresh_release() { : ; }
  push_release() { return 1; }            # first push rejected
  resync_onto_default_branch() { echo ""; }   # re-plan finds nothing to cut

  run cut_release 1.2.3
  assert_success
  assert_output --partial "concurrent release already cut"
}

@test "cut_release: a tagged version is skipped before any arm or push runs" {
  export RELEASE_PUSH_ATTEMPTS=5
  tip_state() { echo tagged; }
  cut_fresh_release() { echo "RELEASE-RAN" >&2; }
  tag_recorded_tip() { echo "TAG-RAN" >&2; }
  push_release() { echo "PUSH-RAN" >&2; return 0; }

  run cut_release 1.2.3
  assert_success
  assert_output --partial "Tag already exists"
  refute_output --partial "RELEASE-RAN"
  refute_output --partial "TAG-RAN"
  refute_output --partial "PUSH-RAN"
}

@test "cut_release: a recorded tip takes the tag arm, not the release arm" {
  export RELEASE_PUSH_ATTEMPTS=5
  tip_state() { echo recorded; }
  cut_fresh_release() { echo "RELEASE-RAN" >&2; }
  tag_recorded_tip() { echo "TAG-RAN" >&2; }
  push_release() { return 0; }

  run cut_release 1.2.3
  assert_success
  assert_output --partial "TAG-RAN"
  refute_output --partial "RELEASE-RAN"
}

@test "tip_state: tagged, recorded, or unreleased" {
  make_manifest_tree
  cd "$WORK"

  run tip_state 1.2.3
  assert_output "unreleased"

  write_manifest_at 1.2.3 4
  git add manifest.json
  git commit -q -m "chore: release 1.2.3 [skip ci]"
  run tip_state 1.2.3
  assert_output "recorded"

  git tag -a v1.2.3 -m v1.2.3
  run tip_state 1.2.3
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

@test "plan_version: in CI the first pass trusts PLANNED_VERSION" {
  make_fake_cli
  SHELLOPS_DIR="$FAKE" CI=1 PLANNED_VERSION="1.0.0" RELEASE_BUMP=auto \
    run plan_version
  assert_success
  assert_output "1.0.0"
}

@test "plan_version: fresh re-plans inline instead of trusting PLANNED_VERSION" {
  make_fake_cli
  SHELLOPS_DIR="$FAKE" CI=1 PLANNED_VERSION="1.0.0" RELEASE_BUMP=auto \
    run plan_version fresh
  assert_success
  assert_output "9.9.9"
}

@test "prepare: a repository without a crate records manifest.json alone and tags it" {
  make_manifest_tree
  cd "$WORK"
  stub_forge_reads
  plan_version() { echo "1.2.3"; }

  run prepare
  assert_success
  assert_output --partial "Releasing 1.2.3"

  run git -C "$ORIGIN" log -1 --format=%s main
  assert_output "chore: release 1.2.3 (!12, !15) [skip ci]"
  run git -C "$ORIGIN" show --name-only --format= main
  assert_output "manifest.json"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
  run jq -r .latest manifest.json
  assert_output "1.2.3"
}

@test "prepare: a crate at a non-default path is synced into the same commit" {
  make_manifest_tree
  write_manifest_at 1.2.2 3 backend/Cargo.toml
  mkdir -p "$WORK/backend"
  printf 'version = "1.2.2"\n' > "$WORK/backend/Cargo.toml"
  : > "$WORK/backend/Cargo.lock"
  git -C "$WORK" add backend
  git -C "$WORK" commit -q -m "crate"
  git -C "$WORK" push -q origin main
  cd "$WORK"
  stub_forge_reads
  plan_version() { echo "1.2.3"; }
  sync_crate() {
    printf 'version = "%s"\n' "$1" > backend/Cargo.toml
    echo "synced" > backend/Cargo.lock
  }
  cargo_workspace_sync_manifests() { @arr backend/Cargo.toml; }

  run prepare
  assert_success

  run git -C "$ORIGIN" show --name-only --format= main
  assert_output "backend/Cargo.lock
backend/Cargo.toml
manifest.json"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
}

@test "prepare: a tip that already records the version is tagged without a new commit" {
  make_manifest_tree
  write_manifest_at 1.2.3 4
  git -C "$WORK" add manifest.json
  git -C "$WORK" commit -q -m "chore: release 1.2.3 [skip ci]"
  git -C "$WORK" push -q origin main
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  stub_forge_reads
  plan_version() { echo "1.2.3"; }

  run prepare
  assert_success
  assert_output --partial "already records 1.2.3"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l 1.2.3
  assert_output "1.2.3"
}

@test "prepare: a version that is already tagged is a clean no-op" {
  make_manifest_tree
  git -C "$WORK" tag -a v1.2.3 -m v1.2.3
  git -C "$WORK" push -q origin v1.2.3
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  stub_forge_reads
  plan_version() { echo "1.2.3"; }

  run prepare
  assert_success
  assert_output --partial "Tag already exists for 1.2.3"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l
  assert_output "v1.2.3"
}

@test "prepare: off the default branch in CI it refuses before touching anything" {
  make_manifest_tree
  local tip
  tip="$(git -C "$WORK" rev-parse HEAD)"
  cd "$WORK"
  plan_version() { echo "1.2.3"; }

  CI_COMMIT_BRANCH="feat/topic" run prepare
  assert_failure
  assert_output --partial "refusing to run off the default branch"

  run git -C "$ORIGIN" rev-parse main
  assert_output "$tip"
  run git -C "$ORIGIN" tag -l
  assert_output ""
}

@test "release_commit_message: names the reviews the release covers, or just the version" {
  release_refs() { echo "!12, !15"; }
  run release_commit_message 1.2.3
  assert_output "chore: release 1.2.3 (!12, !15) [skip ci]"

  release_refs() { :; }
  run release_commit_message 1.2.3
  assert_output "chore: release 1.2.3 [skip ci]"
}

@test "release_refs: spells each review merged since the last tag the forge's way" {
  latest_tag_date() { echo "2026-01-01T00:00:00Z"; }
  forge_default_branch() { echo "main"; }
  forge_merged_reviews_since() {
    @arr "$(@obj '.iid' 12 '.merged_at' 'x')" "$(@obj '.iid' 15 '.merged_at' 'y')"
  }

  run release_refs
  assert_output "!12, !15"
}

@test "parse_prepare_args: prepare takes no options but help" {
  run parse_prepare_args --cargo-path x
  assert_failure
  assert_output --partial "Unknown option: --cargo-path"
}
