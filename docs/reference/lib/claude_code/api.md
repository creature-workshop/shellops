# lib/claude_code/api.sh (module)

The Claude Code CLI, `claude`, as a pinned tool.

Anthropic publishes the CLI as an npm package whose install step places the
native binary for the host platform inside it, and its own install script
fetches whichever version is current into the user's home. This library
installs the version ops.lock pins into the tools home instead, with Node's
bundled npm and prefix-scoped, so a job on a plain image provisions it like
any other tool, the tools cache carries it between jobs, and a bump is a
lock change. The binary is native, so the bin directory PATH carries links
straight to it and nothing runs through node.

The tool plugin beside this file, claude-code.tool.op.sh, hands the version
over. A lock entry naming this tool needs `node`, which is what brings npm.

## Public functions

### `claude_code__home`

Prints the directory Claude Code versions install under: CLAUDE_CODE_HOME
when set, otherwise the claude-code entry of the tools home.

### `claude_code__install_dir`

Prints the install directory for Claude Code version $1, the prefix npm
installs the package under.

    claude_code__install_dir 2.1.274  ->  /home/me/.claude-code/claude-code-2.1.274

### `claude_code__bin_dir`

Prints the directory `claude` is linked in for version $1, the one PATH
gets. The package's own bin sits beside every dependency's, so PATH carries
this directory and not that one.

### `claude_code__installed`

Prints true when Claude Code version $1 is installed in the tools home,
false otherwise.

### `claude_code__install`

Installs Claude Code version $1 into the tools home and puts `claude` on
PATH. The version comes from ops.lock through the tool plugin, the one place
it is written; an empty one fails. A version already installed is only put
on PATH.

### `claude_code__uninstall`

Removes Claude Code version $1 from the tools home.

## Private functions

- `__claude_code__npm_install`
- `__claude_code__link_claude`
- `__claude_code__export_env`

