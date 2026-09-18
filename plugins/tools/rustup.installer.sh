#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2016

source "$SHELLOPS_DIR/plugins/tools/common.sh"
import "$SHELLOPS_DIR/lib/rust/api.sh"

rustup_source_cargo_env

# VAR: `.override` comes from `ops install rustup@<toolchain>` (e.g. fuzz -> nightly);
# otherwise the ops.lock default applies.
__rustup_installer__toolchain="$(@get "$SHELLOPS_TOOL_REQUIREMENTS" '.override' "$(@get "$SHELLOPS_TOOL_REQUIREMENTS" '.toolchain' 'stable')")"
__rustup_installer__components="$(@join "$(@get "$SHELLOPS_TOOL_REQUIREMENTS" '.components' "$(@arr)")" " ")"

USAGE="$(cat <<'HELP'
rustup absent -> bootstrap rustup + the toolchain + components; present ->
install the toolchain and add any missing components, then select it as the
default and put cargo on PATH (recorded to .ops/cache/env.sh, sourced by .envrc)
so every action and CI step sees the toolchain without per-step PATH patching.
HELP
)"

case "${1:-}" in
  -h|--help)
    printf '%s\n' "$USAGE"
    exit 0
    ;;
esac
# Component names are single tokens, so the word split is intended.
# shellcheck disable=SC2086
__rustup__ensure "$__rustup_installer__toolchain" $__rustup_installer__components
rustup default "$__rustup_installer__toolchain"
__rustup__ensure_path

shell_rc_offer_line \
  "Rust's cargo environment" \
  'source "$HOME/.cargo/env"'
