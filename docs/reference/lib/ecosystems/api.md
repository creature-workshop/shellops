# lib/ecosystems/api.sh (module)

The ecosystems a repository is written in, as the manifest declares them once
under `ecosystems` (ADR 000006), and what each does for a release (ADR
000008). A release names no language: it asks every declared ecosystem to
write the version into its own files and to say which files that was.

An ecosystem is a plugin of kind ecosystem (lib/kinds/api.sh says how a kind
loads), a file named <id>.ecosystem.op.sh in the ecosystem's own module
defining @ecosystem.<id>() with these roles, the release roles of ADR 000008
being its first:

  @summary                  The ecosystem in one line.
  @sync_version <version>   Writes the version into the ecosystem's files,
                            refreshing any lockfile and provisioning its own
                            toolchain.
  @version_files            The files that sync writes, as a struct array, so
                            a release commit names exactly them.

ADR 000008 also names @schema, @defaults and @version; nothing calls them
yet, and an ecosystem may leave them out until something does.

A manifest declaring an id no ecosystem is registered under is refused
before anything is written or read. Importing this module loads every
ecosystem under lib/.

## Public functions

### `ecosystems__load`

Loads and registers the ecosystem <id>, whose plugin file has been imported.
See kinds__load.

### `ecosystems__load_ecosystems`

Finds and loads every ecosystem under <root>. See kinds__scan.

### `ecosystems__names`

Prints the ids of every registered ecosystem, as a struct array, in load
order.

### `ecosystems__declared`

Prints the ids the manifest declares, as a struct array sorted by id; empty
for a manifest declaring none.

  ecosystems__declared  ->  ["cargo"]

### `ecosystems__sync_version`

Writes version $1 into every declared ecosystem's files. Non-zero when a
declared ecosystem is not registered or its sync fails.

### `ecosystems__version_files`

Prints the files every declared ecosystem's sync writes, as one array, the
ecosystems sorted by id; empty for a manifest declaring none. Non-zero when a
declared ecosystem is not registered.

  ecosystems__version_files  ->  ["engine/Cargo.lock", "/p/engine/Cargo.toml"]

## Private functions

- `__ecosystems__sync_one`
- `__ecosystems__append_files`
- `__ecosystems__require_registered`
- `__ecosystems__require_one`

