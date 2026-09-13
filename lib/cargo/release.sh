#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/cargo/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/rust/api.sh"

: <<'DOC'
Cargo's release roles (ADR 000008): what a release writes into the crate the
manifest declares under ecosystems.cargo, and which files that writes. The
ecosystems library calls these by id when the manifest declares cargo; nothing
else does.
DOC

: <<'DOC'
Writes version $1 into the declared crate and refreshes its lockfile,
provisioning the toolchain first.
DOC
cargo_release_sync_version() {
  __cargo_release_sync_version__path="$(manifest_get cargo_path)"
  __cargo_release_sync_version__workspace="$(manifest_get cargo_workspace)"

  "$SHELLOPS_DIR/cli/install" rustup
  "$SHELLOPS_DIR/action" cargo sync-version \
    --workspace "$__cargo_release_sync_version__workspace" \
    --cargo-path "$__cargo_release_sync_version__path" \
    "$1"
}

: <<'DOC'
Prints the files the version sync writes, as an array of paths: the lockfile
beside the declared Cargo.toml, then every manifest the sync writes.

  cargo_release_version_files  ->  ["engine/Cargo.lock", "/p/engine/Cargo.toml"]
DOC
cargo_release_version_files() {
  __cargo_release_version_files__crate="$(manifest_get cargo_path)"
  __cargo_release_version_files__lockfile="$(dirname "$__cargo_release_version_files__crate")/Cargo.lock"
  __cargo_release_version_files__manifests="$(__cargo_release__manifests)" || return 1

  @concat "$(@arr "$__cargo_release_version_files__lockfile")" "$__cargo_release_version_files__manifests"
}

: <<'DOC'
The Cargo manifests the version sync writes: the workspace manifest plus every
member that pins an internal dep in workspace mode, the one Cargo.toml
otherwise.
DOC
__cargo_release__manifests() {
  __cargo_release__manifests__path="$(manifest_get cargo_path)"
  if @is_true "$(manifest_get cargo_workspace)"; then
    rust_prepare_cargo
    cargo_workspace_sync_manifests "$__cargo_release__manifests__path"
    return
  fi

  @arr "$__cargo_release__manifests__path"
}
