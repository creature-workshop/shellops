#!/usr/bin/env bats
# shellcheck disable=SC2317

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/zigbuild/api.sh"
}

# ==========================================================================
# __zigbuild__zig_os
# ==========================================================================

@test "zig_os: maps darwin to macos" {
  function xplat_os() { echo "darwin"; }
  export -f xplat_os

  run __zigbuild__zig_os
  assert_success
  assert_output "macos"
}

@test "zig_os: passes linux through unchanged" {
  function xplat_os() { echo "linux"; }
  export -f xplat_os

  run __zigbuild__zig_os
  assert_success
  assert_output "linux"
}

# ==========================================================================
# __zigbuild__zig_tarball_name
# ==========================================================================

@test "tarball name: linux x86_64" {
  function xplat_os() { echo "linux"; }
  function xplat_arch_uname() { echo "x86_64"; }
  export -f xplat_os xplat_arch_uname

  run __zigbuild__zig_tarball_name "0.16.0"
  assert_success
  assert_output "zig-x86_64-linux-0.16.0.tar.xz"
}

@test "tarball name: macos aarch64" {
  function xplat_os() { echo "darwin"; }
  function xplat_arch_uname() { echo "aarch64"; }
  export -f xplat_os xplat_arch_uname

  run __zigbuild__zig_tarball_name "0.16.0"
  assert_success
  assert_output "zig-aarch64-macos-0.16.0.tar.xz"
}

# ==========================================================================
# __zigbuild__zig_install_dir
# ==========================================================================

@test "install dir: uses ZIGBUILD_ZIG_HOME when set" {
  ZIGBUILD_ZIG_HOME="/tmp/test-zig-home"
  function xplat_os() { echo "linux"; }
  function xplat_arch_uname() { echo "x86_64"; }
  export -f xplat_os xplat_arch_uname

  run __zigbuild__zig_install_dir "0.16.0"
  assert_success
  assert_output "/tmp/test-zig-home/zig-x86_64-linux-0.16.0"

  unset ZIGBUILD_ZIG_HOME
}

@test "install dir: defaults to HOME/.zig" {
  unset ZIGBUILD_ZIG_HOME
  function xplat_os() { echo "darwin"; }
  function xplat_arch_uname() { echo "aarch64"; }
  export -f xplat_os xplat_arch_uname

  run __zigbuild__zig_install_dir "0.16.0"
  assert_success
  assert_output "${HOME}/.zig/zig-aarch64-macos-0.16.0"
}

# ==========================================================================
# __zigbuild__is_darwin_triple
# ==========================================================================

@test "is_darwin_triple: matches x86_64-apple-darwin" {
  run __zigbuild__is_darwin_triple "x86_64-apple-darwin"
  assert_success
}

@test "is_darwin_triple: matches aarch64-apple-darwin" {
  run __zigbuild__is_darwin_triple "aarch64-apple-darwin"
  assert_success
}

@test "is_darwin_triple: rejects x86_64-unknown-linux-gnu" {
  run __zigbuild__is_darwin_triple "x86_64-unknown-linux-gnu"
  assert_failure
}

@test "is_darwin_triple: rejects aarch64-unknown-linux-gnu" {
  run __zigbuild__is_darwin_triple "aarch64-unknown-linux-gnu"
  assert_failure
}

@test "is_darwin_triple: rejects empty string" {
  run __zigbuild__is_darwin_triple ""
  assert_failure
}

# ==========================================================================
# zigbuild_strip: ELF targets use zig objcopy
# ==========================================================================

@test "strip: uses zig objcopy for linux triple" {
  local call_log="${BATS_TEST_TMPDIR}/strip_calls"

  function llvm-strip() { return 127; }
  function strip() { return 127; }
  function command() {
    if [[ "${2:-}" == "llvm-strip" || "${2:-}" == "strip" ]]; then return 1; fi
    builtin command "$@"
  }
  function zig() { echo "zig $*" >> "$call_log"; touch "${@: -1}"; }
  export -f zig llvm-strip strip command

  zigbuild_strip "/fake/binary" "x86_64-unknown-linux-gnu"

  run cat "$call_log"
  assert_output "zig objcopy -S /fake/binary /fake/binary.stripped"
}

@test "strip: uses zig objcopy when no triple given" {
  local call_log="${BATS_TEST_TMPDIR}/strip_calls"

  function llvm-strip() { return 127; }
  function strip() { return 127; }
  function command() {
    if [[ "${2:-}" == "llvm-strip" || "${2:-}" == "strip" ]]; then return 1; fi
    builtin command "$@"
  }
  function zig() { echo "zig $*" >> "$call_log"; touch "${@: -1}"; }
  export -f zig llvm-strip strip command

  zigbuild_strip "/fake/binary"

  run cat "$call_log"
  assert_output "zig objcopy -S /fake/binary /fake/binary.stripped"
}

# ==========================================================================
# zigbuild_strip: Darwin targets use llvm-strip
# ==========================================================================

@test "strip: uses llvm-strip for darwin triple" {
  local call_log="${BATS_TEST_TMPDIR}/strip_calls"

  function llvm-strip() { echo "llvm-strip $*" >> "$call_log"; }
  export -f llvm-strip

  zigbuild_strip "/fake/binary" "x86_64-apple-darwin"

  run cat "$call_log"
  assert_output "llvm-strip /fake/binary"
}

@test "strip: uses llvm-strip for aarch64 darwin triple" {
  local call_log="${BATS_TEST_TMPDIR}/strip_calls"

  function llvm-strip() { echo "llvm-strip $*" >> "$call_log"; }
  export -f llvm-strip

  zigbuild_strip "/fake/binary" "aarch64-apple-darwin"

  run cat "$call_log"
  assert_output "llvm-strip /fake/binary"
}

# ==========================================================================
# zigbuild_strip: Darwin skip when cross-compiling from Linux
# ==========================================================================

@test "strip: skips darwin binary when no compatible tool on linux" {
  function xplat_os() { echo "linux"; }
  function command() {
    if [[ "$2" == "llvm-strip" || "$2" == "strip" ]]; then
      return 1
    fi
    builtin command "$@"
  }
  export -f xplat_os command

  run zigbuild_strip "/fake/binary" "x86_64-apple-darwin"
  assert_success
  assert_output --partial "no strip tool available for Mach-O binary, skipping"
}

# ==========================================================================
# zigbuild_strip_all
# ==========================================================================

@test "strip_all: uses correct tool per triple" {
  local call_log="${BATS_TEST_TMPDIR}/strip_all_calls"

  function llvm-strip() { echo "llvm-strip $*" >> "$call_log"; }
  export -f llvm-strip

  local triples='["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'
  zigbuild_strip_all "mybin" "$triples"

  run cat "$call_log"
  assert_line --index 0 "llvm-strip target/x86_64-apple-darwin/release/mybin"
  assert_line --index 1 "llvm-strip target/aarch64-unknown-linux-gnu/release/mybin"
}

# ==========================================================================
# zigbuild_uninstall_zig
# ==========================================================================

@test "uninstall_zig: removes install directory" {
  local zig_home
  zig_home="$(mktemp -d)"
  ZIGBUILD_ZIG_HOME="$zig_home"

  function xplat_os() { echo "linux"; }
  function xplat_arch_uname() { echo "x86_64"; }
  export -f xplat_os xplat_arch_uname

  mkdir -p "$zig_home/zig-x86_64-linux-0.16.0"
  touch "$zig_home/zig-x86_64-linux-0.16.0/zig"

  [[ -d "$zig_home/zig-x86_64-linux-0.16.0" ]]
  zigbuild_uninstall_zig "0.16.0"
  [[ ! -d "$zig_home/zig-x86_64-linux-0.16.0" ]]

  rm -rf "$zig_home"
  unset ZIGBUILD_ZIG_HOME
}

@test "uninstall_zig: no-op when not installed" {
  local zig_home
  zig_home="$(mktemp -d)"
  ZIGBUILD_ZIG_HOME="$zig_home"

  function xplat_os() { echo "linux"; }
  function xplat_arch_uname() { echo "x86_64"; }
  export -f xplat_os xplat_arch_uname

  run zigbuild_uninstall_zig "0.16.0"
  assert_success

  rm -rf "$zig_home"
  unset ZIGBUILD_ZIG_HOME
}
