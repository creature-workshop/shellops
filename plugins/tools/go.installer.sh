#!/usr/bin/env bash
# shellcheck disable=SC2016

source "$SHELLOPS_DIR/plugins/tools/common.sh"

function __go_installer__platform() {
  case "$(uname -s)" in
    Linux) echo "linux" ;;
    Darwin) echo "darwin" ;;
    *)
      error "Unsupported OS for go bootstrap: $(uname -s)"
      return 1
      ;;
  esac
}

function __go_installer__arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *)
      error "Unsupported architecture for go bootstrap: $(uname -m)"
      return 1
      ;;
  esac
}

version="$(__shellops__tool_version go)"

if command -v go >/dev/null 2>&1 && go version | grep -q "go${version} "; then
  export PATH="/usr/local/go/bin:$PATH"
  shell_rc_offer_line \
    "Go to your PATH" \
    'export PATH="/usr/local/go/bin:$PATH"'
  return 0
fi

platform="$(__go_installer__platform)"
arch="$(__go_installer__arch)"
archive="go${version}.${platform}-${arch}.tar.gz"
tmpdir="$(mktemp -d)"

curl -fsSL "https://go.dev/dl/${archive}" -o "$tmpdir/$archive"
sudo rm -rf /usr/local/go
sudo tar -C /usr/local -xzf "$tmpdir/$archive"
rm -rf "$tmpdir"

export PATH="/usr/local/go/bin:$PATH"
shell_rc_offer_line \
  "Go to your PATH" \
  'export PATH="/usr/local/go/bin:$PATH"'
