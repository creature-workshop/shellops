#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/uv/api.sh"

: <<'DOC'
Channel plugin for installing Python applications with `uv tool install`.

uv provisions its own Python interpreter per tool, so nothing extra needs to be
pinned. The pinned uv binary is provided by the channel's `uv` dependency.

Requirements:
  version   package version to install (pinned with `==`)
  package   optional PyPI package name override (defaults to the tool key)
  args      optional extra arguments passed to `uv tool install`
DOC

function __uv_tool__install() {
  local tool="$1"
  local requirements="$2"

  uv_ensure_path

  local version package args
  version=$(@get "$requirements" '.version')
  package=$(@get "$requirements" '.package' "$tool")
  args=$(@get "$requirements" '.args')

  if ! @defined "$args"; then
    args=""
  fi

  # shellcheck disable=SC2086
  uv tool install "${package}==${version}" $args
}

function __uv_tool__uninstall() {
  local tool="$1"
  local requirements="$2"
  local package

  uv_ensure_path

  package=$(@get "$requirements" '.package' "$tool")

  uv tool uninstall "$package"
}

register_channel \
  --name "uv-tool" \
  --installer __uv_tool__install \
  --uninstaller __uv_tool__uninstall \
  --dependency "uv" \
  --dependency-default "$(@obj \
    '.channel' 'script' \
    '.version' '0.11.19' \
    '.needs' '["curl", "ca-certificates"]'
  )"
