#!/bin/sh

import "$SHELLOPS_DIR/lib/xplat/api.sh"
import "$SHELLOPS_DIR/lib/rust/api.sh"
import "$SHELLOPS_DIR/lib/http/api.sh"

: <<'DOC'
Cross-compilation API built on Zig and cargo-zigbuild.

Provides Zig toolchain installation, cargo-zigbuild invocation for
individual or batched target triples, and cross-arch binary stripping
via zig objcopy.
DOC

ZIGBUILD_DEFAULT_ZIG_VERSION="0.16.0"
ZIGBUILD_ZIG_BASE_URL="https://ziglang.org/download"

: <<'DOC'
Installs both Zig and cargo-zigbuild.

  zigbuild_install
  zigbuild_install "0.16.0"
DOC
zigbuild_install() {
  zigbuild_install_zig "${1:-$ZIGBUILD_DEFAULT_ZIG_VERSION}"
  zigbuild_install_cargo_zigbuild
}

: <<'DOC'
Downloads and extracts a Zig binary release for the host platform.
Sets ZIG_DIR in the environment and adds it to PATH.

  zigbuild_install_zig
  zigbuild_install_zig "0.16.0"
DOC
zigbuild_install_zig() {
  __zigbuild_install_zig__version="${1:-$ZIGBUILD_DEFAULT_ZIG_VERSION}"

  if __zigbuild__zig_already_installed "$__zigbuild_install_zig__version"; then
    log "zig $__zigbuild_install_zig__version already installed"
    __zigbuild__export_zig_env "$__zigbuild_install_zig__version"
    return
  fi

  __zigbuild_install_zig__filename="$(__zigbuild__zig_tarball_name "$__zigbuild_install_zig__version")"
  __zigbuild_install_zig__url="${ZIGBUILD_ZIG_BASE_URL}/${__zigbuild_install_zig__version}/${__zigbuild_install_zig__filename}"

  log "downloading zig ${__zigbuild_install_zig__version} from ${__zigbuild_install_zig__url}"
  __zigbuild__download_and_extract "$__zigbuild_install_zig__url" "$__zigbuild_install_zig__filename" "$__zigbuild_install_zig__version"
  __zigbuild__export_zig_env "$__zigbuild_install_zig__version"
  log "zig $(zig version) ready"
}

__zigbuild__zig_already_installed() {
  [ -x "$(__zigbuild__zig_install_dir "$1")/zig" ]
}

__zigbuild__zig_install_dir() {
  __zigbuild__zig_install_dir__os="$(__zigbuild__zig_os)"
  __zigbuild__zig_install_dir__arch="$(xplat_arch_uname)"
  echo "${ZIGBUILD_ZIG_HOME:-${HOME}/.zig}/zig-${__zigbuild__zig_install_dir__arch}-${__zigbuild__zig_install_dir__os}-${1}"
}

__zigbuild__zig_tarball_name() {
  __zigbuild__zig_tarball_name__os="$(__zigbuild__zig_os)"
  __zigbuild__zig_tarball_name__arch="$(xplat_arch_uname)"
  echo "zig-${__zigbuild__zig_tarball_name__arch}-${__zigbuild__zig_tarball_name__os}-${1}.tar.xz"
}

__zigbuild__zig_os() {
  __zigbuild__zig_os__os="$(xplat_os)"
  case "$__zigbuild__zig_os__os" in
    darwin) echo "macos" ;;
    *)      echo "$__zigbuild__zig_os__os" ;;
  esac
}

__zigbuild__download_and_extract() {
  __zigbuild__download_and_extract__url="$1"
  __zigbuild__download_and_extract__zig_home="${ZIGBUILD_ZIG_HOME:-${HOME}/.zig}"

  mkdir -p "$__zigbuild__download_and_extract__zig_home"
  __zigbuild__download_and_extract__tmpfile="$(mktemp)"

  if ! http_download "$__zigbuild__download_and_extract__url" "$__zigbuild__download_and_extract__tmpfile"; then
    return 1
  fi

  tar -xJf "$__zigbuild__download_and_extract__tmpfile" -C "$__zigbuild__download_and_extract__zig_home"
  rm -f "$__zigbuild__download_and_extract__tmpfile"
}

__zigbuild__export_zig_env() {
  __zigbuild__export_zig_env__install_dir="$(__zigbuild__zig_install_dir "$1")"

  export ZIG_DIR="$__zigbuild__export_zig_env__install_dir"
  export PATH="${__zigbuild__export_zig_env__install_dir}:${PATH}"

  if [ -n "${GITHUB_PATH:-}" ]; then
    echo "$__zigbuild__export_zig_env__install_dir" >> "$GITHUB_PATH"
  fi
}

: <<'DOC'
Removes a Zig installation for the given version.

  zigbuild_uninstall_zig "0.16.0"
DOC
zigbuild_uninstall_zig() {
  __zigbuild_uninstall_zig__version="${1:-$ZIGBUILD_DEFAULT_ZIG_VERSION}"
  __zigbuild_uninstall_zig__install_dir="$(__zigbuild__zig_install_dir "$__zigbuild_uninstall_zig__version")"

  if [ -d "$__zigbuild_uninstall_zig__install_dir" ]; then
    log "removing zig ${__zigbuild_uninstall_zig__version}"
    rm -rf "$__zigbuild_uninstall_zig__install_dir"
  else
    log "zig ${__zigbuild_uninstall_zig__version} not installed, nothing to remove"
  fi
}

: <<'DOC'
Installs cargo-zigbuild via cargo install.

  zigbuild_install_cargo_zigbuild
DOC
zigbuild_install_cargo_zigbuild() {
  rust_cargo_install_locked cargo-zigbuild
}

: <<'DOC'
Adds the Rust standard library stub for each target triple via rustup.

  zigbuild_add_targets '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'
DOC
zigbuild_add_targets() {
  @foreach __zigbuild__add_one_target "$1"
}

__zigbuild__add_one_target() {
  __zigbuild__add_one_target__triple="$(@unwrap "$1")"
  log "adding rustup target: ${__zigbuild__add_one_target__triple}"
  rustup target add "$__zigbuild__add_one_target__triple"
}

: <<'DOC'
Builds a Rust project for a single target triple via cargo zigbuild.

  zigbuild_build "x86_64-apple-darwin"
  zigbuild_build "aarch64-unknown-linux-gnu" --no-default-features

Extra arguments are forwarded to cargo zigbuild.
DOC
zigbuild_build() {
  __zigbuild_build__triple="$1"
  shift

  log "building for ${__zigbuild_build__triple}"
  cargo zigbuild --release --target "$__zigbuild_build__triple" "$@"
}

: <<'DOC'
Builds for every triple in a JSON array, forwarding extra cargo flags.

  zigbuild_build_all '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'
  zigbuild_build_all '["x86_64-apple-darwin"]' --no-default-features
DOC
zigbuild_build_all() {
  __zigbuild_build_all__triples="$1"
  shift

  zigbuild_add_targets "$__zigbuild_build_all__triples"
  @foreach __zigbuild__build_one "$__zigbuild_build_all__triples" "$@"
}

__zigbuild__build_one() {
  __zigbuild__build_one__triple="$(@unwrap "$1")"
  shift
  zigbuild_build "$__zigbuild__build_one__triple" "$@"
}

: <<'DOC'
Strips a binary of debug symbols. Detects Mach-O vs ELF and picks
the right tool: llvm-strip for Darwin, zig objcopy for ELF, with
fallbacks to each other and system strip.

  zigbuild_strip "target/x86_64-apple-darwin/release/mybin" "x86_64-apple-darwin"
DOC
zigbuild_strip() {
  __zigbuild_strip__binary="$1"
  __zigbuild_strip__triple="${2:-}"

  log "stripping ${__zigbuild_strip__binary}"

  if __zigbuild__is_darwin_triple "$__zigbuild_strip__triple"; then
    __zigbuild__strip_macho "$__zigbuild_strip__binary" || warn "failed to strip ${__zigbuild_strip__binary}, continuing"
  else
    __zigbuild__strip_elf "$__zigbuild_strip__binary" || warn "failed to strip ${__zigbuild_strip__binary}, continuing"
  fi
}

__zigbuild__is_darwin_triple() {
  case "$1" in
    *-apple-darwin*) return 0 ;;
    *) return 1 ;;
  esac
}

__zigbuild__strip_macho() {
  if command -v llvm-strip >/dev/null 2>&1; then
    llvm-strip "$1"
    return
  fi

  if [ "$(xplat_os)" = "darwin" ] && command -v strip >/dev/null 2>&1; then
    strip "$1"
    return
  fi

  warn "no strip tool available for Mach-O binary, skipping"
}

__zigbuild__strip_elf() {
  if command -v llvm-strip >/dev/null 2>&1; then
    llvm-strip "$1"
    return
  fi

  if command -v zig >/dev/null 2>&1; then
    zig objcopy -S "$1" "${1}.stripped" && mv "${1}.stripped" "$1"
    return
  fi

  strip "$1"
}

: <<'DOC'
Strips debug symbols from a binary across all target triples.

  zigbuild_strip_all "mybin" '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'
DOC
zigbuild_strip_all() {
  @foreach __zigbuild__strip_one "$2" "$1"
}

__zigbuild__strip_one() {
  __zigbuild__strip_one__triple="$(@unwrap "$1")"
  zigbuild_strip "target/${__zigbuild__strip_one__triple}/release/${2}" "$__zigbuild__strip_one__triple"
}
