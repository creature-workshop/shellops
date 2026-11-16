#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/golang/api.sh"

:<<'DOC'
The Go toolchain as a tool plugin: the version the tools declaration pins,
installed from go.dev's release archive with `go` on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file
for the install itself.
DOC
@tool.go() {
  @summary() {
    println "The Go toolchain, at the version the tools declaration pins."
  }

  @install() {
    @get __golang__go_install__version "$1" '.version' ''
    golang__install "$__golang__go_install__version"
  }

  @uninstall() {
    golang__uninstall
  }
}
