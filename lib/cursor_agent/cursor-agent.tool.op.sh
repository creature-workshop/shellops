#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/cursor_agent/api.sh"

:<<'DOC'
The Cursor CLI as a tool plugin: the version ops.lock pins, fetched into the
tools home with `agent` on the recorded PATH. See lib/toolchain/tool.sh for
what the methods mean and api.sh beside this file for the install itself.
DOC
@tool.cursor-agent() {
  @summary() {
    println "The Cursor CLI, agent, at the version ops.lock pins."
  }

  @install() {
    @get __tool_cursor_agent_install__version "$1" '.version' ''
    cursor_agent__install "$__tool_cursor_agent_install__version"
  }

  @uninstall() {
    @get __tool_cursor_agent_uninstall__version "$1" '.version' ''
    cursor_agent__uninstall "$__tool_cursor_agent_uninstall__version"
  }

  @installed() {
    @get __tool_cursor_agent_installed__version "$1" '.version' ''
    cursor_agent__installed "$__tool_cursor_agent_installed__version"
  }
}
