# lib/cargo/ecosystem.sh (fragment)

What the cargo ecosystem does for a release (cargo.ecosystem.op.sh beside
this file): writes the version into the crate the manifest declares under
ecosystems.cargo, and names the files that writes.

## Private functions

- `__cargo__ecosystem__sync_version`
- `__cargo__ecosystem__version_files`
- `__cargo__ecosystem__manifests`

