#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/rustup/api.sh"

:<<'DOC'
rustup as a tool plugin: the Rust toolchain the tools declaration pins, with
its components, made the default and with cargo on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file
for the install itself.
DOC
@tool.rustup() {
  @summary() {
    println "rustup, with the Rust toolchain and the components the tools declaration pins."
  }

  @install() {
    rustup__provision "$1"
  }

  @uninstall() {
    rustup__uninstall
  }

  @installed() {
    @get __rustup__rustup_installed__version "$1" '.version' ''
    rustup__installed "$__rustup__rustup_installed__version" "$1"
  }
}
