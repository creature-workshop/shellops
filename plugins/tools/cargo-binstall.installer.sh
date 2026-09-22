#!/usr/bin/env bash

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/rust/api.sh"

# shellcheck disable=SC2034  # the usage is the file's doc; the script channel sources it with no arguments
USAGE="$(cat <<'HELP'
Installs cargo-binstall from its prebuilt musl release, into the cargo home
lib/rustup names (rustup__cargo_home), alongside the toolchain rustup installed.

cargo-binstall fetches prebuilt crate binaries, so building IT from source
(`cargo install cargo-binstall`) pulls in aws-lc-sys/rustls — a heavy C build
that OOMs CI runners, the very cost binstall exists to avoid. Bootstrap it from
the upstream static musl binary, which needs no Rust toolchain to install.

Sourced by the script channel with the requirement in
SHELLOPS_TOOL_REQUIREMENTS; takes no arguments.
HELP
)"

# CONST: The release to fetch, as the requirement pins it.
__cargo_binstall_installer__VERSION="$(__shellops__tool_version cargo-binstall)"

# CONST: The machine's architecture, which names the musl build.
__cargo_binstall_installer__ARCH="$(uname -m)"

# CONST: The prebuilt static musl tarball of that release.
__cargo_binstall_installer__URL="https://github.com/cargo-bins/cargo-binstall/releases/download/v${__cargo_binstall_installer__VERSION}/cargo-binstall-${__cargo_binstall_installer__ARCH}-unknown-linux-musl.tgz"

# CONST: Where cargo's own binaries live, so binstall sits beside them.
__cargo_binstall_installer__BIN_DIR="$(rustup__cargo_home)/bin"

main() {
  mkdir -p "$__cargo_binstall_installer__BIN_DIR"
  curl --proto '=https' --tlsv1.2 -fsSL "$__cargo_binstall_installer__URL" \
    | tar -xz -C "$__cargo_binstall_installer__BIN_DIR" cargo-binstall
}

main
