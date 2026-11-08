#!/usr/bin/env bash

: <<'DOC'
Making every tool look uninstalled to the code under test.
DOC

: <<'DOC'
Make `command -v <name>` fail for every name but the shell's own functions,
whose names start with "__" or "@", so the code under test finds no tool
installed while the structs library still reaches its backend. The stub is
exported, so a shell the test starts answers the same.

  no_tools_installed
  run self__assert_tool cargo-fuzz
DOC
no_tools_installed() {
  command() {
    case "${2:-}" in
      __* | @*) builtin command "$@" ;;
      *) return 1 ;;
    esac
  }
  export -f command
}
