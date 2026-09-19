# lib/releases/files.sh

*Undocumented.*

## Public functions

### `release_files`

Returns the files a release writes, as an array of paths: the project
manifest, then every version file the declared ecosystems name.

  release_files  ->  ["manifest.json"]                       none declared
  release_files  ->  ["manifest.json", "engine/Cargo.lock", "/p/engine/Cargo.toml"]

The release commit names exactly this set. Committing --all would run git add -A
and sweep whatever the job left untracked in the tree, such as the toolchain
it provisioned to run the sync, into the release.

## Private functions


