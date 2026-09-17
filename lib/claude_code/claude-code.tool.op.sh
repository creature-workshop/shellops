#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/claude_code/api.sh"

:<<'DOC'
The Claude Code CLI as a tool plugin: the version ops.lock pins, installed
into the tools home with `claude` on the recorded PATH. See
lib/toolchain/tool.sh for what the roles mean and api.sh beside this file for
the install itself.
DOC
@tool.claude-code() {
  @summary() {
    printf '%s\n' "The Claude Code CLI, claude, at the version ops.lock pins."
  }

  @install() {
    claude_code__install "$(@get "$1" '.version' '')"
  }

  @uninstall() {
    claude_code__uninstall "$(@get "$1" '.version' '')"
  }

  @installed() {
    claude_code__installed "$(@get "$1" '.version' '')"
  }
}
