#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/node/api.sh"

:<<'DOC'
Node.js as a tool plugin: the version the tools declaration pins, installed
through fnm and made the default, with `node` on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file
for the install itself.
DOC
@tool.node() {
  @summary() {
    println "Node.js, at the version the tools declaration pins, installed through fnm."
  }

  @install() {
    @get __node__node_install__version "$1" '.version' ''
    node__install_node "$__node__node_install__version"
  }

  @uninstall() {
    @get __node__node_uninstall__version "$1" '.version' ''
    node__uninstall_node "$__node__node_uninstall__version"
  }
}
