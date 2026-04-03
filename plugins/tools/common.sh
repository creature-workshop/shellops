#!/usr/bin/env bash

function __shellops__tool_version() {
  local tool="$1"
  # shellcheck disable=SC2154
  jq_get "$__tools_api__registry" ".\"$tool\".version"
}
