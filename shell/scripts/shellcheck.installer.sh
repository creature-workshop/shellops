#!/usr/bin/env bash
set -euo pipefail

if command -v apt-get &>/dev/null; then
  sudo apt-get update -qq && sudo apt-get install -y shellcheck
elif command -v brew &>/dev/null; then
  brew install shellcheck
elif command -v pacman &>/dev/null; then
  sudo pacman -S --noconfirm shellcheck
else
  error "No supported package manager found. Install shellcheck manually."
  exit 1
fi
