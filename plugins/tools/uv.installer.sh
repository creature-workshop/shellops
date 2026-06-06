#!/usr/bin/env bash

import "$SHELLOPS_DIR/plugins/tools/common.sh" \
  "$SHELLOPS_DIR/lib/uv/api.sh"

version="$(__shellops__tool_version uv)"

uv_install_uv "$version"
