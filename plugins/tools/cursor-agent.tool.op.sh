#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/cursor_agent/api.sh"

:<<'DOC'
The Cursor CLI as a tool plugin: the version ops.lock pins, fetched into the
tools home with `agent` on the recorded PATH. See lib/toolchain/tool.sh for
what the roles mean and lib/cursor_agent/api.sh for the install itself.
DOC
@tool.cursor-agent() {
  @summary() {
    printf '%s\n' "The Cursor CLI, agent, at the version ops.lock pins."
  }

  @install() {
    cursor_agent__install "$(@get "$1" '.version' '')"
  }

  @uninstall() {
    cursor_agent__uninstall "$(@get "$1" '.version' '')"
  }

  @installed() {
    cursor_agent__installed "$(@get "$1" '.version' '')"
  }
}
