#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/node/api.sh"

:<<'DOC'
fnm, the Node version manager, as a tool plugin: the version the tools
declaration pins, fetched into the tools home with `fnm` on the recorded
PATH. See lib/toolchain/tool.sh for what the methods mean and api.sh beside
this file for the install itself.
DOC
@tool.fnm() {
  @summary() {
    println "fnm, the Node version manager, at the version the tools declaration pins."
  }

  @install() {
    @get __node__fnm_install__version "$1" '.version' ''
    node__install_fnm "$__node__fnm_install__version"
  }

  @uninstall() {
    node__uninstall_fnm
  }
}
