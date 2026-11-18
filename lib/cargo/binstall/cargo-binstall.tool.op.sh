#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/cargo/binstall/_tool.sh"

:<<'DOC'
cargo-binstall as a tool plugin: the version the tools declaration pins,
installed from its prebuilt release into cargo's bin directory. See
lib/toolchain/tool.sh for what the methods mean and _tool.sh beside this
file for the install itself.
DOC
@tool.cargo-binstall() {
  @summary() {
    println "cargo binstall, which installs a Rust crate from its prebuilt binary."
  }

  @install() {
    @get __cargo__binstall__cargo_binstall_install__version "$1" '.version' ''
    cargo__binstall__tool__install "$__cargo__binstall__cargo_binstall_install__version"
  }

  @uninstall() {
    cargo__binstall__tool__uninstall
  }
}
