#!/usr/bin/env bash

: <<'DOC'
Returns the normalized OS name for the current platform.

  cross_platform_os
  # => linux | darwin
DOC
function cross_platform_os() {
  case "$(uname -s)" in
    Linux)  echo "linux" ;;
    Darwin) echo "darwin" ;;
    *)
      error "Unsupported OS: $(uname -s)"
      return 1
      ;;
  esac
}

: <<'DOC'
Returns the normalized CPU architecture.

Uses dpkg on Debian-based systems for accuracy (reflects multiarch config),
falls back to uname -m mapping otherwise.

  cross_platform_arch
  # => amd64 | arm64
DOC
function cross_platform_arch() {
  if command -v dpkg >/dev/null 2>&1; then
    dpkg --print-architecture
    return
  fi

  local machine
  machine="$(uname -m)"
  case "$machine" in
    x86_64)  echo "amd64" ;;
    aarch64) echo "arm64" ;;
    *)       echo "$machine" ;;
  esac
}

: <<'DOC'
Returns the platform-appropriate rust shared library filename for a given name.

  shared_lib_filename godot
  # => libgodot.so  (Linux)
  # => libgodot.dylib (macOS)
DOC
function shared_lib_filename() {
  local name="$1"
  case "$(uname -s)" in
    Darwin) echo "lib${name}.dylib" ;;
    *)      echo "lib${name}.so" ;;
  esac
}
