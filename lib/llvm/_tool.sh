#!/bin/sh

import "$SHELLOPS_DIR/lib/system_packages/api.sh"

: <<'FRAGMENT'
llvm-strip itself, installed from the system's packages. The system
package llvm-<version>-tools provides the binary as llvm-strip-<version>,
so the install links it under the plain name, where lib/llvm/api.sh and
every build script find it.
FRAGMENT

: <<'PUB_FUN'
Installs llvm-strip from LLVM major version $1 and puts it on PATH as
`llvm-strip`. Fails, and links nothing, when the package cannot be
installed.

  llvm__tool__install_strip 14

args:
  $1  The LLVM major version
PUB_FUN
llvm__tool__install_strip() {
  __llvm__tool__install_strip__version="${1:?usage: llvm__tool__install_strip <version>}"

  system_packages__install "llvm-${__llvm__tool__install_strip__version}-tools" || return 1
  ln -sf \
    "/usr/bin/llvm-strip-${__llvm__tool__install_strip__version}" \
    "$(__llvm__tool__strip_link)"
}

: <<'PUB_FUN'
Removes the llvm-strip that llvm__tool__install_strip installed from LLVM
major version $1: the link under the plain name, then the system package.

  llvm__tool__uninstall_strip 14

args:
  $1  The LLVM major version
PUB_FUN
llvm__tool__uninstall_strip() {
  __llvm__tool__uninstall_strip__version="${1:?usage: llvm__tool__uninstall_strip <version>}"

  rm -f "$(__llvm__tool__strip_link)"
  system_packages__remove "llvm-${__llvm__tool__uninstall_strip__version}-tools"
}

: <<'FUN'
Prints the path that llvm-strip is linked at.
FUN
__llvm__tool__strip_link() {
  println /usr/local/bin/llvm-strip
}
