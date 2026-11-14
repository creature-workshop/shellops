#!/bin/sh

: <<'MODULE'
The LLVM tools. llvm-strip removes the debug symbols from a binary of any
architecture and object format, so one build host strips the binaries it
cross-compiles for the others.
MODULE

: <<'PUB_FUN'
Strips the debug symbols from the binary $1 in place with llvm-strip.
Fails when llvm-strip is not on PATH or cannot read the binary.

  llvm__strip target/x86_64-apple-darwin/release/mybin
PUB_FUN
llvm__strip() {
  llvm-strip "$1"
}
