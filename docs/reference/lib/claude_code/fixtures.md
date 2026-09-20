# lib/claude_code/fixtures.sh (fragment)

Fixtures for the claude-code domain: an npm that installs the package the way
the real one does, the platform binary at bin/claude.exe under the prefix's
node_modules. Both the npm and the binary are real scripts under fixtures/.

## Public functions

### `claude_code__fixture_version`

Prints the version the fixture binary answers `--version` with.

    claude_code__fixture_version  ->  2.1.274

### `claude_code__fixture_npm`

Lays the fixture npm out under directory $1, creating it, and prints the bin
directory a test puts on PATH so the install runs that npm. The binary the
npm installs sits in a package directory beside that bin, where the npm
looks for it.

    claude_code__fixture_npm "$tmp"  ->  $tmp/bin

## Private functions


