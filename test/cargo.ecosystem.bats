#!/usr/bin/env bats
# Covers the cargo ecosystem, cargo.ecosystem.op.sh over ecosystem.sh: the
# files its version sync writes for a single crate and for a workspace, and
# the sync handing the manifest's path and workspace flag to cargo
# sync-version after provisioning rustup. The roles are reached the way the
# ecosystems library reaches them, through the ecosystem kind.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/ecosystems/api.sh"
}

# The declaration a crate-bearing test needs, without a tree: the crate at
# $1, a workspace when $2 is true.
stub_manifest_crate() {
  export STUB_CRATE="$1"
  export STUB_WORKSPACE="$2"
  ecosystems__declaration() {
    @obj '.cargo' "$(@obj '.path' "$STUB_CRATE" '.workspace' "$STUB_WORKSPACE")"
  }
}

# A fake SHELLOPS_DIR whose cli/install and action record what they were
# asked, so the sync's calls can be read back. The install also reports the
# toolchain's state on stdout, as rustup does.
make_fake_tooling() {
  FAKE="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$FAKE/cli"
  printf '#!/usr/bin/env bash\necho "install $*" >> "%s"\necho "1.95.0-x86_64-unknown-linux-gnu unchanged - rustc 1.95.0"\n' "$FAKE/calls" > "$FAKE/cli/install"
  printf '#!/usr/bin/env bash\necho "action $*" >> "%s"\n' "$FAKE/calls" > "$FAKE/action"
  chmod +x "$FAKE/cli/install" "$FAKE/action"
}

@test "cargo version_files: a single crate names the lockfile beside it and its Cargo.toml" {
  stub_manifest_crate backend/Cargo.toml false

  run kinds__call ecosystem cargo version_files
  assert_success
  assert_output "$(@arr backend/Cargo.lock backend/Cargo.toml)"
}

@test "cargo version_files: a workspace activates cargo, then names the lockfile and every manifest the sync writes" {
  stub_manifest_crate engine/Cargo.toml true
  CARGO_PREPARED=
  rustup__prepare_cargo() { CARGO_PREPARED=1; }
  cargo__workspace_sync_manifests() {
    [ "$CARGO_PREPARED" = 1 ] || return 1
    @arr "$1" engine/member/Cargo.toml
  }

  run kinds__call ecosystem cargo version_files
  assert_success
  assert_output "$(@arr engine/Cargo.lock engine/Cargo.toml engine/member/Cargo.toml)"
}

@test "cargo sync_version: provisions rustup, then hands the manifest's path and workspace to cargo sync-version" {
  stub_manifest_crate engine/Cargo.toml true
  make_fake_tooling

  SHELLOPS_DIR="$FAKE" run kinds__call ecosystem cargo sync_version 1.2.3
  assert_success
  assert_equal "$(cat "$FAKE/calls")" "install rustup
action cargo sync-version --workspace true --cargo-path engine/Cargo.toml 1.2.3"
}

@test "cargo sync_version: prints nothing, and what the installer reports goes to stderr" {
  stub_manifest_crate engine/Cargo.toml true
  make_fake_tooling

  SHELLOPS_DIR="$FAKE" run --separate-stderr kinds__call ecosystem cargo sync_version 1.2.3
  assert_success
  assert_output ""
  assert_equal "$stderr" "1.95.0-x86_64-unknown-linux-gnu unchanged - rustc 1.95.0"
}
