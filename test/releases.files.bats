#!/usr/bin/env bats
# Covers lib/releases/files.sh: the version files a release rewrites, the set
# shellops itself names, and check B read over a range of commits: the
# commits that touch a version file together with a file outside the set.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/files.sh"

  TMPROOT="$(mktemp -d)"
  WORK="$TMPROOT/work"
  make_repo
  export PROJ="$WORK"
  export GIT_REPO="$WORK"
}

teardown() {
  rm -rf "$TMPROOT"
}

git_w() {
  git -C "$WORK" -c user.email=t@t -c user.name=t -c tag.gpgSign=false -c commit.gpgSign=false "$@"
}

# A repository with the version files and a README on main, at BASE.
make_repo() {
  git init -q -b main "$WORK"
  mkdir -p "$WORK/engine" "$WORK/.ops"
  printf '{"release":{"latest":"1.2.2"}}\n' > "$WORK/.ops/lock"
  printf 'version = "1.2.2"\n' > "$WORK/engine/Cargo.toml"
  : > "$WORK/engine/Cargo.lock"
  echo seed > "$WORK/README.md"
  git_w add -A
  git_w commit -q -m "seed"
  BASE="$(git_w rev-parse HEAD)"
}

# The ecosystems as a release reads them here: a cargo workspace whose
# version files are the lockfile and the workspace manifest, the latter
# named from the filesystem's root as the ecosystem names it.
stub_ecosystem() {
  ecosystems__version_files() { @arr __ecosystems__version_files__out engine/Cargo.lock "$WORK/engine/Cargo.toml"; println "$__ecosystems__version_files__out"; }
}

# Commits the files given, each written to, as one commit under <message>.
commit_touching() {
  message="$1"
  shift
  for file in "$@"; do
    echo "$message" >> "$WORK/$file"
  done
  git_w add -A
  git_w commit -q -m "$message"
}

@test "releases__commits_mixing_version_files: a bump that touches the version files alone, and commits touching none, hold check B" {
  stub_ecosystem
  commit_touching "chore: version 1.2.3-dev" .ops/lock engine/Cargo.toml engine/Cargo.lock
  commit_touching "docs: readme" README.md

  run releases__commits_mixing_version_files "$BASE" HEAD
  assert_success
  assert_struct "[]"
}

@test "releases__commits_mixing_version_files: a commit mixing a version file with another is named with the files outside the set" {
  stub_ecosystem
  commit_touching "docs: readme" README.md
  commit_touching "feat: bump and change" .ops/lock README.md engine/Cargo.lock
  mixing="$(git_w rev-parse HEAD)"
  commit_touching "fix: more" README.md

  run releases__commits_mixing_version_files "$BASE" HEAD
  assert_success
  @len count "$output"
  assert_equal "$count" 1
  @get commit "$output" '.[0].commit'
  assert_equal "$commit" "$mixing"
  @get files "$output" '.[0].files'
  @join joined "$files" ","
  assert_equal "$joined" "README.md"
}

@test "releases__commits_mixing_version_files: a version file the ecosystem named from the filesystem's root is still one of the set" {
  stub_ecosystem
  commit_touching "chore: version" engine/Cargo.toml

  run releases__commits_mixing_version_files "$BASE" HEAD
  assert_success
  assert_struct "[]"
}

@test "releases__commits_mixing_version_files: nothing after the base is nothing to name" {
  stub_ecosystem
  run releases__commits_mixing_version_files "$BASE" HEAD
  assert_success
  assert_struct "[]"
}

@test "releases__release_files: on shellops, the lock, the workspace lockfile and every Cargo manifest the version sync writes" {
  command -v cargo >/dev/null 2>&1 || skip "cargo is not installed"
  export PROJ="$SHELLOPS_DIR"
  @obj __manifest__API_CACHE

  run releases__release_files
  assert_success
  @map mapped __releases__files__relative "$output"
  @arr paths \
    .ops/lock \
    engine/Cargo.lock \
    engine/Cargo.toml \
    engine/cli/Cargo.toml \
    engine/lowering/Cargo.toml \
    engine/parser/Cargo.toml \
    engine/resolver/Cargo.toml
  assert_equal "$mapped" "$paths"
}
