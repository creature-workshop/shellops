#!/bin/sh

import "$SHELLOPS_DIR/lib/shell_rc/api.sh"

: <<'DOC'
uv (Astral) toolchain API.

Installs a pinned uv via its official standalone installer and exposes the
uv tool bin directory on PATH. uv is used as the Python tool runner behind the
`uv-tool` install channel; it provisions its own Python, so callers do not need
a separate python3 pin.
DOC

UV_DEFAULT_VERSION="0.11.19"
UV_BASE_URL="https://astral.sh/uv"

: <<'DOC'
Directory uv installs its own binary and `uv tool` shims into.

Honors UV_INSTALL_DIR (also consumed by the official installer) and falls back
to the XDG default the installer would otherwise pick.
DOC
uv_bin_dir() {
  echo "${UV_INSTALL_DIR:-${XDG_BIN_HOME:-$HOME/.local/bin}}"
}

: <<'DOC'
Downloads and runs the official uv standalone installer for a pinned version.

The installer is told not to edit shell rc files (UV_NO_MODIFY_PATH=1); PATH
persistence is handled explicitly via uv_ensure_path so behavior matches the
rustup installer pattern.

  uv_install_uv
  uv_install_uv "0.11.19"
DOC
uv_install_uv() {
  __uv_install_uv__version="${1:-$UV_DEFAULT_VERSION}"
  __uv_install_uv__install_dir="$(uv_bin_dir)"

  if command -v uv >/dev/null 2>&1; then
    log "uv $(uv --version) already installed"
    uv_ensure_path
    return 0
  fi

  __uv_install_uv__installer="$(curl --proto '=https' --tlsv1.2 -fsSL "${UV_BASE_URL}/${__uv_install_uv__version}/install.sh")"

  UV_NO_MODIFY_PATH=1 UV_INSTALL_DIR="$__uv_install_uv__install_dir" sh -c "$__uv_install_uv__installer"

  uv_ensure_path
  log "$(uv --version) ready"
}

: <<'DOC'
Removes uv and everything it installed (managed Pythons, tools, cache).

  uv_uninstall_uv
DOC
uv_uninstall_uv() {
  uv_ensure_path

  command -v uv >/dev/null 2>&1 || return 0

  uv cache clean || true
  rm -rf "$(uv python dir 2>/dev/null)" "$(uv tool dir 2>/dev/null)" 2>/dev/null || true
  uv self uninstall || true
}

: <<'DOC'
Prepends the uv bin dir to PATH (and GITHUB_PATH in CI), then offers to persist
it to the user's shell rc. uv installs both itself and `uv tool` shims here, so
this is all that is needed for `command -v <tool>` to resolve.

  uv_ensure_path
DOC
uv_ensure_path() {
  __uv_ensure_path__install_dir="$(uv_bin_dir)"

  export PATH="${__uv_ensure_path__install_dir}:${PATH}"

  if [ -n "${GITHUB_PATH:-}" ]; then
    echo "$__uv_ensure_path__install_dir" >> "$GITHUB_PATH"
  fi

  shell_rc_offer_line \
    "the uv tool bin directory" \
    "export PATH=\"${__uv_ensure_path__install_dir}:\$PATH\""
}
