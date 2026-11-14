#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/cargo/prebuilt.sh" \
  "$SHELLOPS_DIR/lib/rustup/api.sh" \
  "$SHELLOPS_DIR/lib/xplat/api.sh"

: <<'FRAGMENT'
cargo-binstall itself, installed from the static musl binary its GitHub
release publishes, into cargo's bin directory beside the toolchain rustup
installed.

cargo-binstall fetches prebuilt crate binaries. Building it from source
with `cargo install cargo-binstall` compiles aws-lc-sys and rustls, a heavy
C build that runs CI runners out of memory, which is the cost binstall
exists to avoid. The static musl binary needs no Rust toolchain to install.
The archive comes through lib/cargo/prebuilt.sh, so a download mirror and a
GitHub token apply to it as they do to every other release archive.
FRAGMENT

# CONST: The release archive, by the template cargo-binstall's own metadata uses.
__cargo__binstall__tool__RELEASE="https://github.com/cargo-bins/cargo-binstall/releases/download/v{ version }/cargo-binstall-{ target }.tgz"

: <<'PUB_FUN'
Installs cargo-binstall version $1 into cargo's bin directory. Fails when
the download fails or the archive holds no cargo-binstall.

  cargo__binstall__tool__install 1.18.0

args:
  $1  The cargo-binstall version
PUB_FUN
cargo__binstall__tool__install() {
  __cargo__binstall__tool__install__url="$(cargo__prebuilt__url \
    "$__cargo__binstall__tool__RELEASE" \
    "$1" \
    "$(__cargo__binstall__tool__target)"
  )"

  cargo__prebuilt__install \
    cargo-binstall \
    "$__cargo__binstall__tool__install__url" \
    "$(__cargo__binstall__tool__bin_dir)"
}

: <<'PUB_FUN'
Removes cargo-binstall from cargo's bin directory. Succeeds when it is not
there.
PUB_FUN
cargo__binstall__tool__uninstall() {
  rm -f "$(__cargo__binstall__tool__bin_dir)/cargo-binstall"
}

: <<'FUN'
Prints the target triple of the statically linked build for the machine's
architecture.

  __cargo__binstall__tool__target  ->  x86_64-unknown-linux-musl
FUN
__cargo__binstall__tool__target() {
  xplat__target_triple "$(xplat__arch_uname)" unknown linux musl
}

: <<'FUN'
Prints the directory cargo keeps its binaries in.
FUN
__cargo__binstall__tool__bin_dir() {
  println "$(rustup__cargo_home)/bin"
}
