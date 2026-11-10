#!/usr/bin/env bash
# The shared harness of the cargo-sync-version suites: sources the action with
# its main guarded off, stubs the cargo layer at the shell-function level (no
# Rust toolchain), and stands up the crate-repo fixture. The stubs still write,
# because the push cases have nothing to commit otherwise, and `cargo update`
# refreshes the lockfile beside the manifest it is pointed at -- the
# distinction the nested-crate case turns on. The push cases keep the real
# cli/git-commit, whose pathspec is the guarantee under test.
# shellcheck disable=SC2317,SC2030,SC2031,SC2034

cargo_sync_version_setup() {
  load helpers/setup.bash

  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/cargo/sync-version"
  import "$SHELLOPS_DIR/lib/cargo/fixtures.sh"

  # Push mode commits wherever it is standing, so no case starts in a directory
  # that has a repository over it. The cases that need one cd into their own.
  cd "$BATS_TEST_TMPDIR" || return 1

  WROTE="$BATS_TEST_TMPDIR/wrote"
  rustup__prepare_cargo() { :; }
  cargo__set_workspace_version() { record_write workspace "$1" "${2:-}"; }
  cargo__set_crate_version() { record_write crate "$2" "${3:-}"; }
  cargo() { :; }
}

# Record which table the version went into and which manifest it was aimed at,
# so a case can assert on the argv the parser built without reaching into the
# action's globals across `run`.
record_write() {
  printf '%s version=%s path=%s\n' "$1" "$2" "$3" > "$WROTE"
}

# Refuse every step that touches the tree, for the cases asserting a guard fires
# before anything is written.
forbid_writes() {
  rustup__prepare_cargo() { echo 'rustup__prepare_cargo should not have run' >&2; exit 1; }
  cargo__set_workspace_version() { echo 'the workspace should not have been written' >&2; exit 1; }
  cargo__set_crate_version() { echo 'the crate should not have been written' >&2; exit 1; }
}

# Stand in for the real writer.
stub_cargo_writer() {
  cargo__set_workspace_version() { cargo__fixture_write_version "$1" "$2"; }
  cargo__set_crate_version() { cargo__fixture_write_version "$2" "$3"; }
  cargo__workspace_sync_manifests() { @arr __cargo__workspace_sync_manifests__out "${1:-$CARGO_MANIFEST_FILE}"; println "$__cargo__workspace_sync_manifests__out"; }
  cargo() { refresh_stub_lockfile "$@"; }
}


# Stand in for `cargo update`, which refreshes the lockfile beside the manifest
# it is pointed at. That is what makes the project root's lockfile the wrong
# file for a nested workspace to commit.
refresh_stub_lockfile() {
  local manifest="$CARGO_MANIFEST_FILE"
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --manifest-path)
        manifest="$2"
        shift
        ;;
    esac
    shift
  done
  cargo__fixture_lock_beside "$manifest"
}

# Stand up the cargo module's crate-repo fixture in this test's own directory and
# name its two halves the way the cases below read them.
make_repo_with_crate() {
  __make_repo_with_crate__repo="$(cargo__fixture_crate_repo "$BATS_TEST_TMPDIR" "$1")"
  @get ORIGIN "$__make_repo_with_crate__repo" '.origin'
  @get WORK "$__make_repo_with_crate__repo" '.work'
}
