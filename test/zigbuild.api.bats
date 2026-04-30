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
# zigbuild_strip: tool selection
# ==========================================================================

@test "strip: prefers zig objcopy when zig is available" {
  local call_log="${BATS_TEST_TMPDIR}/strip_calls"

  function zig() { echo "zig $*" >> "$call_log"; }
  export -f zig

  zigbuild_strip "/fake/binary"

  run cat "$call_log"
  assert_output "zig objcopy -S /fake/binary /fake/binary"
}
