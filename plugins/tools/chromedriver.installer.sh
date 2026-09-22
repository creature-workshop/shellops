#!/usr/bin/env bash

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/chromedriver/api.sh"

version="$(__shellops__tool_version chromedriver)"

chromedriver__install "$version"
