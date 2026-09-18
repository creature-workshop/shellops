#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/node/api.sh"

: <<'FUN'
Channel plugin for installing npm packages with `npm install --prefix`, one
home per tool (lib/node/packages.sh).

A library package is as much a tool here as a CLI: the channel's probe
answers installed when the pinned version sits under the tool's home, so
`ops install` skips a package that is there and `ops install --check` sees
one that puts nothing on PATH.

Requirements:
  version   package version to install
  pkg       optional npm package name when it differs from the tool name
  bin       optional script inside the package the tool's executable runs;
            given, a shim of the tool's name goes onto PATH
DOC
FUN
__npm_channel__install() {
  __npm_channel__install__tool="$1"
  __npm_channel__install__package="$(__npm_channel__package "$1" "$2")"
  __npm_channel__install__version="$(@get "$2" '.version')"
  __npm_channel__install__bin="$(@get "$2" '.bin' '')"

  node_package_install \
    "$__npm_channel__install__tool" \
    "$__npm_channel__install__package" \
    "$__npm_channel__install__version" \
    || return 1

  if @defined "$__npm_channel__install__bin"; then
    node_package_shim \
      "$__npm_channel__install__tool" \
      "$__npm_channel__install__package" \
      "$__npm_channel__install__bin"
  fi
}

__npm_channel__uninstall() {
  node_package_uninstall "$1"
}

: <<'FUN'
Prints true when the pinned version of the tool's package is installed.

  __npm_channel__installed puppeteer-core '{"version":"25.9.0"}'  ->  true
FUN
__npm_channel__installed() {
  node_package_installed "$1" "$(__npm_channel__package "$1" "$2")" "$(@get "$2" '.version')"
}

: <<'FUN'
Prints the npm package a tool entry installs: its pkg when given, the tool
name otherwise.

  __npm_channel__package prettier '{"version":"3.6.2"}'                  ->  prettier
  __npm_channel__package tsc '{"version":"5.9.2","pkg":"typescript"}'    ->  typescript
FUN
__npm_channel__package() {
  @get "$2" '.pkg' "$1"
}

:<<'DOC'
The npm channel: one channel plugin. See lib/toolchain/channel.sh for what
the roles mean.
DOC
@channel.npm() {
  @summary() {
    printf '%s\n' "npm packages, one home per tool, with the npm Node bundles."
  }

  @install_tool() {
    __npm_channel__install "$@"
  }

  @uninstall_tool() {
    __npm_channel__uninstall "$@"
  }

  @probe() {
    __npm_channel__installed "$@"
  }

  @dependency() {
    printf 'node\n'
  }
}
