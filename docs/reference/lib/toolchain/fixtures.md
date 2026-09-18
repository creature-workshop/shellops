# lib/toolchain/fixtures.sh (fragment)

Fixtures for the toolchain domain: a tool's library, lib/<tool>/api.sh under
an owner, laid out the way the script channel finds one, with the compiled
copy import resolves the library through (ADR 000013).

A fixture takes the directory it builds into and reads nothing from the
harness running it.

## Public functions

### `toolchain__fixture_tool_library`

Writes the library of the tool $2 under the owner directory $1 from the
definitions on stdin, and the library's compiled copy under that owner's
compiled tree, so an import of the library through the owner succeeds.
Prints the library's path.

    toolchain__fixture_tool_library "$owner" faketool <<'API'
    faketool_installed() { printf 'false\n'; }
    API
      ->  $owner/lib/faketool/api.sh

## Private functions


