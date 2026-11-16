#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/zigbuild/api.sh"

:<<'DOC'
Zig as a tool plugin: the version the tools declaration pins, fetched into
the tools home with `zig` on the recorded PATH. See lib/toolchain/tool.sh
for what the methods mean and api.sh beside this file for the install itself.
DOC
@tool.zig() {
  @summary() {
    println "Zig, at the version the tools declaration pins."
  }

  @install() {
    @get __zigbuild__zig_install__version "$1" '.version' ''
    zigbuild__install_zig "$__zigbuild__zig_install__version"
  }

  @uninstall() {
    @get __zigbuild__zig_uninstall__version "$1" '.version' ''
    zigbuild__uninstall_zig "$__zigbuild__zig_uninstall__version"
  }
}
