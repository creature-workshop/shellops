# lib/cursor_agent/fixtures.sh (fragment)

Fixtures for the cursor-agent domain: a package shaped the way Cursor ships
the CLI, one enclosing directory holding the `cursor-agent` executable and
its bundle, as a tarball. The executable is a real script under fixtures/.

## Public functions

### `cursor_agent__fixture_version`

Prints the version the fixture executable answers `--version` with.

    cursor_agent__fixture_version  ->  2026.09.15-d2fe57e

### `cursor_agent__fixture_package`

Builds the package tarball under directory $1, creating it, and prints the
tarball's path.

    cursor_agent__fixture_package "$tmp"  ->  $tmp/agent-cli-package.tar.gz

## Private functions


