#!/usr/bin/env bash
set -euo pipefail

if command -v apt-get &>/dev/null; then
  sudo apt-get remove -y shellcheck
elif command -v brew &>/dev/null; then
  brew uninstall shellcheck
elif command -v pacman &>/dev/null; then
  sudo pacman -R --noconfirm shellcheck
else
  error "No supported package manager found. Remove shellcheck manually."
  exit 1
fi
