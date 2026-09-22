# lib/rustup/api.sh (module)

Where the Rust toolchain lives and how it gets there: the cargo and rustup
homes, the rustup installer and uninstaller, and adding a toolchain with its
components to a rustup a cache restored. Every function settles both homes
before it runs anything, so an installer, a later job step and a developer
shell all find the one toolchain.

## Public functions

### `rustup__cargo_home`

Prints the directory cargo keeps its binaries and registry in. A CARGO_HOME the
caller set wins; otherwise it is the shellops tool home for cargo, so a CI job
that points SHELLOPS_TOOLS_HOME at a cached directory keeps the toolchain in
the cache, and a developer shell keeps ~/.cargo.

    rustup__cargo_home                                        ->  /home/me/.cargo
    SHELLOPS_TOOLS_HOME=/p/.ops/cache/tools rustup__cargo_home  ->  /p/.ops/cache/tools/cargo

### `rustup__home`

Prints the directory rustup keeps its toolchains in, on the same terms as
rustup__cargo_home: a RUSTUP_HOME the caller set wins, otherwise the shellops tool
home for rustup.

    rustup__home                                        ->  /home/me/.rustup
    SHELLOPS_TOOLS_HOME=/p/.ops/cache/tools rustup__home  ->  /p/.ops/cache/tools/rustup

### `rustup__prepare_cargo`

Points CARGO_HOME and RUSTUP_HOME at the toolchain, sources the rustup/cargo
env file and prepends cargo's bin dir to PATH.

For an action that needs cargo in a fresh subprocess. `ops install` provisions
cargo and records it to .ops/cache/env.sh (sourced by .envrc); this is the
in-process equivalent for code paths that run before that activation.

  rustup__prepare_cargo

### `rustup__source_cargo_env`

*Undocumented.*

### `rustup__install`

Runs the upstream rustup installer, into the homes __rustup__adopt_homes
settles on, and leaves cargo on PATH for this process and for the steps after
it.

  rustup__install "1.28.2" -y --profile minimal

args:
  $1  The rustup version to install, or "" for whatever upstream serves
  $@  The remaining arguments, passed to the installer script

| Argument | Meaning |
| --- | --- |
| `$1` | The rustup version to install, or "" for whatever upstream serves |
| `$@` | The remaining arguments, passed to the installer script |

### `rustup__uninstall`

Hands the rustup installation the two homes it was installed under and asks it
to remove itself, so `ops uninstall rustup` takes out the toolchain this
project provisioned rather than one in the developer's $HOME.

## Private functions

- `__rustup__export_homes`
- `__rustup__adopt_homes`
- `__rustup__ensure_path`
- `__rustup__ensure`
- `__rustup__install_with_toolchain`
- `__rustup__install_toolchain`
- `__rustup__add_component`

