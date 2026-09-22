# lib/system_packages/repo_apt.sh (fragment)

Sets up a third-party apt repository. It installs the repository's signing key
into a keyring of its own, then writes an apt source that trusts only that key
and asks only for this machine's architecture. A repository already set up is
left as it is; a new one leaves the package indexes due for a refresh.

## Private functions

- `__system_packages__add_repo_apt`

