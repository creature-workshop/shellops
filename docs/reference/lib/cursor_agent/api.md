# lib/cursor_agent/api.sh (module)

The Cursor CLI, `agent`, as a pinned tool.

Cursor publishes the CLI as one tarball per version and platform, and its
own install script fetches whichever version the script was cut for into
the user's home. This library fetches the version ops.lock pins into the
tools home instead, so a job on a plain image provisions it like any other
tool, the tools cache carries it between jobs, and a bump is a lock change.
The tool plugin beside this file, cursor-agent.tool.op.sh, hands the
version over; the cursor-cli agent adaptor (lib/agents/cursor-cli) is what
runs it.

## Public functions

### `cursor_agent__home`

Prints the directory Cursor CLI versions install under: CURSOR_AGENT_HOME
when set, otherwise the cursor-agent entry of the tools home.

### `cursor_agent__install_dir`

Prints the install directory for Cursor CLI version $1.

### `cursor_agent__bin_dir`

Prints the directory `agent` is linked in for version $1, the one PATH gets.
The package itself is hundreds of files, so PATH carries this and not it.

### `cursor_agent__tarball_url`

Prints the URL of the package for Cursor CLI version $1 on this platform.
Cursor spells the platform as linux or darwin over x64 or arm64; a host it
does not build for fails naming its architecture.

    cursor_agent__tarball_url 2026.09.15-d2fe57e
    -> https://downloads.cursor.com/lab/2026.09.15-d2fe57e/linux/x64/agent-cli-package.tar.gz

### `cursor_agent__installed`

Prints true when Cursor CLI version $1 is installed in the tools home, false
otherwise.

### `cursor_agent__install`

Installs Cursor CLI version $1 into the tools home and puts `agent` on PATH.
The version comes from ops.lock through the tool plugin, the one place it
is written; an empty one fails. A version already installed is only put on
PATH.

### `cursor_agent__uninstall`

Removes Cursor CLI version $1 from the tools home.

## Private functions

- `__cursor_agent__os`
- `__cursor_agent__arch`
- `__cursor_agent__download_and_extract`
- `__cursor_agent__link_agent`
- `__cursor_agent__export_env`

