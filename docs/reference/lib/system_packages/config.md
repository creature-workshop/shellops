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

`__system_packages__root_without_sudo`, `__system_packages__cfg`

