#!/usr/bin/env bats
# Covers `action release` prepare's resilience to a moving default branch:
# the atomic branch+tag push, the bounded retry loop, the resync-and-re-plan
# recovery, plan_version's cached-vs-fresh resolution, and the bump commit
# naming only the files the sync wrote.
#
# The loop tests stub the side-effecting helpers (version_guard,
# sync_language_manifests, commit_and_tag, push_release, resync_...) so the
# control flow runs in isolation; those overrides look unreachable to the
# linter, hence the next directive.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/release"

  TMPROOT="$(mktemp -d)"
  export CI_DEFAULT_BRANCH="main"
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
# a workspace sync writes: here that is the workspace manifest alone.
stub_cargo_sync_manifests() {
  cargo_workspace_sync_manifests() { @arr "$WORK/engine/Cargo.toml"; }
}

# Stage a local bump commit + tag for v$1 on top of the working clone's tip.
stage_bump() {
  git -C "$WORK" commit -q --allow-empty -m "chore: bump to v${1} [skip ci]"
  git -C "$WORK" tag -a "v${1}" -m "v${1}"
}

@test "push_release: a fast-forward push lands the bump commit and the tag on origin" {
  make_origin_and_clone
  cd "$WORK"
  stage_bump 1.2.3
  local bump
  bump="$(git rev-parse HEAD)"

  run push_release 1.2.3
  assert_success

  run git ls-remote --tags "$ORIGIN" "refs/tags/v1.2.3"
  assert_output --partial "refs/tags/v1.2.3"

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
  run git ls-remote --tags "$ORIGIN" "refs/tags/v1.2.3"
  assert_output ""
}

@test "release_files: names the project manifest, the lockfile, and every synced Cargo.toml" {
  make_release_tree
  cd "$WORK"
  stub_cargo_sync_manifests

  run release_files
  assert_success
  assert_output "$(@arr manifest.json engine/Cargo.lock "$WORK/engine/Cargo.toml")"
}

@test "commit_and_tag: commits the synced files alone and leaves the job's untracked tree out" {
  make_release_tree
  cd "$WORK"
  stub_cargo_sync_manifests
  # What the sync wrote...
  echo '{"latest":"1.2.3"}' > manifest.json
  printf '[workspace]\nmembers = []\n\n[workspace.package]\nversion = "1.2.3"\n' > engine/Cargo.toml
  echo 'version = 4' > engine/Cargo.lock
  # ...and what the job left behind: the toolchain it provisioned, and output.
  mkdir -p .rustup/toolchains/stable/bin
  : > .rustup/toolchains/stable/bin/cargo
  : > stray.log

  run commit_and_tag 1.2.3
  assert_success

  run git show --name-only --format= HEAD
  assert_output "engine/Cargo.lock
engine/Cargo.toml
manifest.json"

  run git tag -l v1.2.3
  assert_output "v1.2.3"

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

  run git -C "$WORK" tag -l "v1.2.3"
  assert_output ""

  run git -C "$WORK" rev-parse HEAD
  assert_output "$expected_tip"
}

@test "cut_release: retries onto the new tip after a rejected push, then succeeds" {
  export RELEASE_PUSH_ATTEMPTS=5
  version_guard() { return 0; }
  sync_language_manifests() { : ; }
  commit_and_tag() { : ; }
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
  version_guard() { return 0; }
  sync_language_manifests() { : ; }
  commit_and_tag() { : ; }
  push_release() { return 1; }            # always rejected
  resync_onto_default_branch() { echo "1.2.3"; }

  run cut_release 1.2.3
  assert_failure
  assert_output --partial "after 3 attempts"
}

@test "cut_release: stops cleanly when a concurrent run already cut the version" {
  export RELEASE_PUSH_ATTEMPTS=5
  version_guard() { return 0; }
  sync_language_manifests() { : ; }
  commit_and_tag() { : ; }
  push_release() { return 1; }            # first push rejected
  resync_onto_default_branch() { echo ""; }   # re-plan finds nothing to cut

  run cut_release 1.2.3
  assert_success
  assert_output --partial "concurrent release already cut"
}

@test "cut_release: skips before syncing or pushing when the tag already exists" {
  export RELEASE_PUSH_ATTEMPTS=5
  version_guard() { return 1; }           # tag already exists
  sync_language_manifests() { echo "SYNC-RAN" >&2; }
  commit_and_tag() { echo "COMMIT-RAN" >&2; }
  push_release() { echo "PUSH-RAN" >&2; return 0; }

  run cut_release 1.2.3
  assert_success
  assert_output --partial "Tag already exists"
  refute_output --partial "SYNC-RAN"
  refute_output --partial "PUSH-RAN"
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
