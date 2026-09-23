# lib/releases/files.sh (module)

The files a release rewrites: the project manifest and every version file the
declared ecosystems name. The release commit names exactly this set, and a
branch move vouches for a rewritten version record by the same set (ADR
000034), so the set is defined once, here, for both.

## Public functions

### `releases__release_files`

Returns the files a release writes, as an array of paths: the project
manifest, then every version file the declared ecosystems name.

  releases__release_files  ->  ["manifest.json"]                       none declared
  releases__release_files  ->  ["manifest.json", "engine/Cargo.lock", "/p/engine/Cargo.toml"]

The release commit names exactly this set. Committing --all would run git add -A
and sweep whatever the job left untracked in the tree, such as the toolchain
it provisioned to run the sync, into the release.

## Private functions


