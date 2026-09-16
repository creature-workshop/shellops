#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/self/api.sh"

: <<'DOC'
Channel plugin for installing Go tools with `go install`.

Installs into $GOPATH/bin, which defaults to the `go` tool home (lib/self
self_tool_home) and records that bin dir for warm runs; an exported GOPATH
wins over the default.

Requirements:
  version   module version to install
  pkg       required Go module path
DOC

function __go_install__install() {
  local tool="$1"
  local requirements="$2"

  local version pkg
  version=$(@get "$requirements" '.version')
  pkg=$(@get "$requirements" '.pkg')

  if ! @defined "$pkg"; then
    error "go-install tool '$tool' requires a 'pkg' field in manifest"
    return 1
  fi

  if ! command -v go >/dev/null 2>&1; then
    error "go-install tool '$tool' requires Go on PATH (install the 'go' tool first)"
    return 1
  fi

  export GOPATH="${GOPATH:-$(self_tool_home go)}"
  export PATH="$GOPATH/bin:$PATH"
  self_add_persistent_path "$GOPATH/bin"
  go install "${pkg}@v${version}"
}

function __go_install__uninstall() {
  local tool="$1"
  local bin_path
  bin_path="$(command -v "$tool" 2>/dev/null || true)"

  if [[ -n "$bin_path" ]]; then
    rm -f "$bin_path"
  fi
}

:<<'DOC'
The go-install channel: one channel plugin. See lib/toolchain/channel.sh for
what the roles mean.
DOC
@channel.go-install() {
  @summary() {
    printf '%s\n' "Go tools into the Go tool home, with go install."
  }

  @install() {
    __go_install__install "$@"
  }

  @uninstall() {
    __go_install__uninstall "$@"
  }

  @dependency() {
    printf 'go\n'
  }

  @dependency_default() {
    @obj \
      '.channel' 'script' \
      '.version' '1.25.5'
  }
}
