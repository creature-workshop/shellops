#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/claude_code/api.sh"

:<<'DOC'
The Claude Code CLI as a tool plugin: the version ops.lock pins, installed
into the tools home with `claude` on the recorded PATH. See
lib/toolchain/tool.sh for what the methods mean and api.sh beside this file for
the install itself.
DOC
@tool.claude-code() {
  @summary() {
    println "The Claude Code CLI, claude, at the version ops.lock pins."
  }

  @install() {
    @get __tool_claude_code_install__version "$1" '.version' ''
    claude_code__install "$__tool_claude_code_install__version"
  }

  @uninstall() {
    @get __tool_claude_code_uninstall__version "$1" '.version' ''
    claude_code__uninstall "$__tool_claude_code_uninstall__version"
  }

  @installed() {
    @get __tool_claude_code_installed__version "$1" '.version' ''
    claude_code__installed "$__tool_claude_code_installed__version"
  }
}
