#!/usr/bin/env bash

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/uv/api.sh"

version="$(__shellops__tool_version uv)"

uv_install_uv "$version"
