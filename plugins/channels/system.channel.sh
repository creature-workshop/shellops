#!/usr/bin/env bash

: <<'DOC'
Channel plugin for tools installed by the system package manager layer.

Requirements:
  version   preferred package version when supported by the host manager
DOC

function __system_channel__install() {
  local tool="$1"
  local requirements="$2"
  local version
  version=$(jq_get "$requirements" '.version')
  system_packages_install "$tool" "$version"
}

function __system_channel__uninstall() {
  local tool="$1"
  system_packages_remove "$tool"
}

register_channel \
  --name "system" \
  --installer __system_channel__install \
  --uninstaller __system_channel__uninstall
