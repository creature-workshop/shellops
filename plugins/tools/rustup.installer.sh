#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2016

source "$SHELLOPS_DIR/plugins/tools/common.sh"

if [[ -f "$HOME/.cargo/env" ]]; then
  source "$HOME/.cargo/env"
fi

if command -v rustup >/dev/null 2>&1; then
  shell_rc_offer_line \
    "Rust's cargo environment" \
    'source "$HOME/.cargo/env"'
  return 0
fi

version="$(__shellops__tool_version rustup)"

RUSTUP_VERSION="$version" \
  sh -c "$(curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs)" -- -y --no-modify-path

if [[ -f "$HOME/.cargo/env" ]]; then
  source "$HOME/.cargo/env"
fi

shell_rc_offer_line \
  "Rust's cargo environment" \
  'source "$HOME/.cargo/env"'
