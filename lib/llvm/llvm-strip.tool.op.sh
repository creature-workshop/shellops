#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/llvm/_tool.sh"

:<<'DOC'
llvm-strip as a tool plugin: the LLVM major version the tools declaration
pins, installed from the system's packages with `llvm-strip` on PATH. See
lib/toolchain/tool.sh for what the methods mean and _tool.sh beside this
file for the install itself.
DOC
@tool.llvm-strip() {
  @summary() {
    println "llvm-strip, from the LLVM major version the tools declaration pins."
  }

  @install() {
    @get __llvm__llvm_strip_install__version "$1" '.version' ''
    llvm__tool__install_strip "$__llvm__llvm_strip_install__version"
  }

  @uninstall() {
    @get __llvm__llvm_strip_uninstall__version "$1" '.version' ''
    llvm__tool__uninstall_strip "$__llvm__llvm_strip_uninstall__version"
  }
}
