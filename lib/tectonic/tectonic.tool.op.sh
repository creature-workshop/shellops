#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/tectonic/api.sh"

:<<'DOC'
Tectonic as a tool plugin: the version the tools declaration pins, fetched
into the tools home with `tectonic` on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file
for the install itself.
DOC
@tool.tectonic() {
  @summary() {
    println "Tectonic, the TeX engine, at the version the tools declaration pins."
  }

  @install() {
    @get __tectonic__tectonic_install__version "$1" '.version' ''
    tectonic__install "$__tectonic__tectonic_install__version"
  }

  @uninstall() {
    @get __tectonic__tectonic_uninstall__version "$1" '.version' ''
    tectonic__uninstall "$__tectonic__tectonic_uninstall__version"
  }

  @installed() {
    @get __tectonic__tectonic_installed__version "$1" '.version' ''
    tectonic__installed "$__tectonic__tectonic_installed__version"
  }
}
