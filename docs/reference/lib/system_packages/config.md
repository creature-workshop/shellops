# lib/system_packages/config.sh (fragment)

What the installer knows about each package manager and each distro: for apt,
brew, dnf and pacman, the command that finds the manager on the machine and the
commands it queries, installs, removes, updates and adds a repo with; for each
supported distro, the managers to try in order, its own first and brew last.

A caller reads one command out of the table with __system_packages__cfg:

  __system_packages__cfg dnf install  ->  "sudo dnf install -y"

Supporting a new manager takes a command object here, a word in
__system_packages__MANAGERS, and a place in the rows of the distros it serves.

## Private functions

- `__system_packages__root_without_sudo`
- `__system_packages__cfg`

## Constants and variables

### `__system_packages__CONFIG` (private constant)

Each manager's command set is its own nested @obj, composed into the
top-level config under the manager's key — @obj within @obj, so a
manager's keys/values live in one self-contained object rather than as
flat dotted paths on the parent.

apt's install line is written for a machine with nobody watching it.
--no-install-recommends holds the install down to what the requested
tools actually need; a recommended package a tool merely suggests is
one nothing here calls. DEBIAN_FRONTEND travels through env because
sudo clears the environment it inherits, and without it a package whose
configure step asks a question waits for an answer that never comes.

### `__system_packages__DISTROS` (private constant)

Each distro's row is a space-separated list: POSIX sh has no arrays.

