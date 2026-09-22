# lib/system_packages/repo_dnf.sh (fragment)

Sets up a third-party dnf repository, two ways. A config naming a .repo file
hands that file to dnf as the vendor published it; a config carrying a base URL
and a signing key instead has the repository written out from them and the key
imported. A repository already set up is left as it is.

## Private functions

- `__system_packages__add_repo_dnf`
- `__system_packages__add_repo_dnf_from_file`
- `__system_packages__add_repo_dnf_manual`

