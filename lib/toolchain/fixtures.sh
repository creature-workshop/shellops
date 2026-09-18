#!/bin/sh

import "$SHELLOPS_DIR/lib/compile/api.sh"

: <<'DOC'
Fixtures for the toolchain domain: a tool's library, lib/<tool>/api.sh under
an owner, laid out the way the script channel finds one, with the compiled
copy import resolves the library through (ADR 000013).

A fixture takes the directory it builds into and reads nothing from the
harness running it.
DOC

: <<'DOC'
Writes the library of the tool $2 under the owner directory $1 from the
definitions on stdin, and the library's compiled copy under that owner's
compiled tree, so an import of the library through the owner succeeds.
Prints the library's path.

    toolchain__fixture_tool_library "$owner" faketool <<'API'
    faketool_installed() { printf 'false\n'; }
    API
      ->  $owner/lib/faketool/api.sh
DOC
toolchain__fixture_tool_library() {
  __toolchain__fixture_tool_library__owner="$1"
  __toolchain__fixture_tool_library__api="lib/$2/api.sh"

  mkdir -p "$__toolchain__fixture_tool_library__owner/lib/$2"
  cat > "$__toolchain__fixture_tool_library__owner/$__toolchain__fixture_tool_library__api"
  (
    cd "$__toolchain__fixture_tool_library__owner" || exit 1
    PROJ="$__toolchain__fixture_tool_library__owner" \
      compile__write "$__toolchain__fixture_tool_library__api"
  ) >/dev/null 2>&1 || return 1

  printf '%s\n' "$__toolchain__fixture_tool_library__owner/$__toolchain__fixture_tool_library__api"
}
