# lib/system_packages/api.sh (module)

Installs and removes system packages on whatever machine this runs on, across
apt, brew, dnf and pacman. system_packages__install, _remove, _update, _exists,
_installed, _add_repo and _distro are the whole surface a caller needs, and
they stay in this file because putting the parts beside it in the right order
is what this file is for: each one detects the machine before it acts, and an
install refreshes the package indexes before it asks for anything.

An install goes to the manager the distro prefers, and where that manager does
not carry the package, to the next one that does. A version is pinned where
the manager can pin one.

The parts live beside this file: config.sh holds the manager and distro tables,
detect.sh says what this machine is, operations.sh runs a manager's commands,
fallback.sh chooses between managers, and placeholders.sh with repo_apt.sh,
repo_brew.sh, repo_dnf.sh and repo_pacman.sh set up third-party repositories.

## Public functions

### `system_packages__exists`

*Undocumented.*

### `system_packages__installed`

Returns success when the package is actually installed on the system.

This differs from system_packages__exists, which only reports whether a
package is *available* in a configured repo (e.g. apt-cache show). Install
skip-logic must query the installed-package database (dpkg/rpm/pacman/brew),
otherwise every repo-known package looks "installed" and is never installed.

Usage: system_packages__installed git

### `system_packages__install`

*Undocumented.*

### `system_packages__remove`

*Undocumented.*

### `system_packages__update`

*Undocumented.*

### `system_packages__add_repo`

Configures a third-party package repository for the active manager.

The repo_json argument is a JSON object keyed by manager name (apt, dnf,
pacman). Only the entry matching the detected manager is used; others are
ignored. If the detected manager has no entry, this is a no-op.

Usage: system_packages__add_repo "$name" "$repo_json"

### `system_packages__distro`

Returns the detected distro ID (e.g. ubuntu, fedora, macos).

Usage: system_packages__distro

## Private functions

- `__system_packages__normalize_build_tool`

