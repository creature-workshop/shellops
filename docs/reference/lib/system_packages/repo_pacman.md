# lib/system_packages/repo_pacman.sh (fragment)

Sets up a third-party pacman repository. It receives and locally signs the
repository's key when the config carries one, then appends the repository and
its signature level to pacman's configuration. A repository already there is
left as it is; a new one leaves the package indexes due for a refresh.

## Private functions

- `__system_packages__add_repo_pacman`

