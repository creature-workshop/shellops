#!/usr/bin/env bash

: <<'DOC'
Channel plugin for installing Rust crates with `cargo install`.

Requirements:
  version   crate version to install
  crate     optional crate name override
  args      optional extra arguments passed to `cargo install`
DOC

function __cargo__install__install() {
  local tool="$1"
  local requirements="$2"

  local version crate args
  version=$(@get "$requirements" '.version')
  crate=$(@get "$requirements" '.crate' "$tool")
  args=$(@get "$requirements" '.args')

  if ! @defined "$args"; then
    args=""
  fi

  # shellcheck disable=SC2086
  cargo install "$crate" --version "$version" $args
}

function __cargo__install__uninstall() {
  local tool="$1"
  local requirements="$2"
  local crate
  crate=$(@get "$requirements" '.crate' "$tool")

  cargo uninstall -v "$crate"
}

:<<'DOC'
The cargo-install channel: one channel plugin. See lib/toolchain/channel.sh
for what the roles mean.
DOC
@channel.cargo-install() {
  @summary() {
    printf '%s\n' "Rust crates built from source, with cargo install."
  }

  @install_tool() {
    __cargo__install__install "$@"
  }

  @uninstall_tool() {
    __cargo__install__uninstall "$@"
  }

  @dependency() {
    printf 'rustup\n'
  }

  @dependency_default() {
    @obj \
      '.channel' 'script' \
      '.version' '1.28.2' \
      '.needs' "$(@arr build-essential)"
  }
}
