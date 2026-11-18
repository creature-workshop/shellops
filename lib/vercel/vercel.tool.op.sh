#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/vercel/api.sh"

:<<'DOC'
The Vercel CLI as a tool plugin: the version the tools declaration pins,
installed under the CLI home with `vercel` on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file
for the install itself.
DOC
@tool.vercel() {
  @summary() {
    println "The Vercel CLI, for deploying and managing Vercel projects."
  }

  @install() {
    @get __vercel__vercel_install__version "$1" '.version' ''
    vercel__install_cli "$__vercel__vercel_install__version"
  }

  @uninstall() {
    vercel__uninstall_cli
  }
}
