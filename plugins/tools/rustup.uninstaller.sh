#!/usr/bin/env bash
# shellcheck disable=SC1091

if [[ -f "$HOME/.cargo/env" ]]; then
  source "$HOME/.cargo/env"
fi

if command -v rustup >/dev/null 2>&1; then
  rustup self uninstall -y
fi
