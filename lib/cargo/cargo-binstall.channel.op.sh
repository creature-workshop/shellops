#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/xplat/api.sh"

: <<'DOC'
Channel plugin for installing Rust crates with `cargo binstall`.

Requirements:
  version   crate version to install
  crate     optional crate name override
  args      optional extra arguments passed to `cargo binstall`
  musl      optional; prefer the statically linked musl build on Linux
DOC

function __cargo__binstall__install() {
  local tool="$1"
  local requirements="$2"

  local version crate args
  @get version "$requirements" '.version'
  @get crate "$requirements" '.crate' "$tool"
  @get args "$requirements" '.args'

  if ! @defined "$args"; then
    args=""
  fi

  if __cargo__binstall__wants_musl "$requirements"; then
    args="$args --target $(__cargo__binstall__musl_target)"
  fi

  # shellcheck disable=SC2086
  cargo binstall -y $args "${crate}@${version}"
}

: <<'FUN'
Succeeds when the entry asks for the statically linked musl build.
FUN
function __cargo__binstall__wants_musl() {
  local musl default
  @false default
  @get musl "$1" '.musl' "$default"
  @is_true "$musl"
}

: <<'FUN'
Target triple for the host's statically linked musl build.

A crate's default (gnu) artifact is built against whatever glibc its release
runner had, so it can refuse to start on an older distro -- cargo-tarpaulin's
0.35.4 gnu build needs GLIBC 2.38 and dies on Ubuntu 22.04's 2.35. The musl
build is static and runs anywhere. Derived from the host arch rather than
hardcoded, so aarch64 machines resolve their own artifact.
FUN
function __cargo__binstall__musl_target() {
  xplat__target_triple "$(xplat__arch_uname)" "unknown" "linux" "musl"
}

function __cargo__binstall__uninstall() {
  local tool="$1"
  local requirements="$2"
  local crate
  @get crate "$requirements" '.crate' "$tool"

  cargo uninstall -v "$crate"
}

:<<'DOC'
The cargo-binstall channel: one channel plugin. See lib/toolchain/channel.sh
for what the roles mean.
DOC
@channel.cargo-binstall() {
  @summary() {
    println "Rust crates from their prebuilt binaries, with cargo binstall."
  }

  @install_tool() {
    __cargo__binstall__install "$@"
  }

  @uninstall_tool() {
    __cargo__binstall__uninstall "$@"
  }

  @dependency() {
    printf 'cargo-binstall\n'
  }

  @dependency_default() {
    @obj __at_out \
      '.channel' 'cargo-install' \
      '.version' '1.18.0' \
      '.crate' 'cargo-binstall'
    println "$__at_out"
  }
}
