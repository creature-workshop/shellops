#!/usr/bin/env bash

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/rust/api.sh"

USAGE="$(cat <<'HELP'
Installs cargo-binstall from its prebuilt musl release, into the cargo home
lib/rustup names (rustup_cargo_home), alongside the toolchain rustup installed.

cargo-binstall fetches prebuilt crate binaries, so building IT from source
(`cargo install cargo-binstall`) pulls in aws-lc-sys/rustls — a heavy C build
that OOMs CI runners, the very cost binstall exists to avoid. Bootstrap it from
the upstream static musl binary, which needs no Rust toolchain to install.
HELP
)"

case "${1:-}" in
  -h|--help)
    printf '%s\n' "$USAGE"
    exit 0
    ;;
esac

__cargo_binstall_installer__version="$(__shellops__tool_version cargo-binstall)"
__cargo_binstall_installer__arch="$(uname -m)"
__cargo_binstall_installer__url="https://github.com/cargo-bins/cargo-binstall/releases/download/v${__cargo_binstall_installer__version}/cargo-binstall-${__cargo_binstall_installer__arch}-unknown-linux-musl.tgz"
__cargo_binstall_installer__bin_dir="$(rustup_cargo_home)/bin"

mkdir -p "$__cargo_binstall_installer__bin_dir"

curl --proto '=https' --tlsv1.2 -fsSL "$__cargo_binstall_installer__url" \
  | tar -xz -C "$__cargo_binstall_installer__bin_dir" cargo-binstall
