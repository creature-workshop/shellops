#!/usr/bin/env bash

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/cursor_agent/api.sh"

version="$(__shellops__tool_version cursor-agent)"

cursor_agent__uninstall "$version"
