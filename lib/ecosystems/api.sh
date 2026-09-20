#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh"

: <<'MODULE'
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
MODULE

__ecosystems__ROLES="summary schema defaults version sync_version version_files"
__ecosystems__REQUIRED="sync_version version_files"

: <<'PUB_FUN'
Loads and registers the ecosystem <id>, whose plugin file has been imported.
See kinds_load.
PUB_FUN
ecosystems_load() {
  kinds_load ecosystem "$1" "$__ecosystems__ROLES" "$__ecosystems__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every ecosystem under <root>. See kinds_scan.
PUB_FUN
ecosystems_load_ecosystems() {
  kinds_scan ecosystem "$1" "$__ecosystems__ROLES" "$__ecosystems__REQUIRED"
}

: <<'PUB_FUN'
Prints the ids of every registered ecosystem, as a struct array, in load
order.
PUB_FUN
ecosystems_names() {
  kinds_names ecosystem
}

: <<'PUB_FUN'
Prints the ids the manifest declares, as a struct array sorted by id; empty
for a manifest declaring none.

  ecosystems_declared  ->  ["cargo"]
PUB_FUN
ecosystems_declared() {
  @keys "$(manifest_get ecosystems)"
}

: <<'PUB_FUN'
Writes version $1 into every declared ecosystem's files. Non-zero when a
declared ecosystem is not registered or its sync fails.
PUB_FUN
ecosystems_sync_version() {
  __ecosystems__require_registered || return 1
  @foreach __ecosystems__sync_one "$(ecosystems_declared)" "$1"
}

: <<'FUN'
@foreach callback: writes version $2 through the wrapped ecosystem $1.
FUN
__ecosystems__sync_one() {
  kinds_call ecosystem "$(@unwrap "$1")" sync_version "$2"
}

: <<'PUB_FUN'
Prints the files every declared ecosystem's sync writes, as one array, the
ecosystems sorted by id; empty for a manifest declaring none. Non-zero when a
declared ecosystem is not registered.

  ecosystems_version_files  ->  ["engine/Cargo.lock", "/p/engine/Cargo.toml"]
PUB_FUN
ecosystems_version_files() {
  __ecosystems__require_registered || return 1
  @reduce __ecosystems__append_files "$(ecosystems_declared)" "$(@arr)"
}

: <<'FUN'
@reduce callback: the files of the wrapped ecosystem $2 appended to the
accumulator $1.
FUN
__ecosystems__append_files() {
  @concat "$1" "$(kinds_call ecosystem "$(@unwrap "$2")" version_files)"
}

: <<'FUN'
Succeeds quietly when every declared ecosystem is registered; otherwise
names the first that is not, and the ecosystems there are, and returns 1
before any role runs.
FUN
__ecosystems__require_registered() {
  @foreach __ecosystems__require_one "$(ecosystems_declared)"
}

: <<'FUN'
@foreach callback: fails when the wrapped ecosystem $1 is not registered.
See kinds_require_known.
FUN
__ecosystems__require_one() {
  kinds_require_known ecosystem "$(@unwrap "$1")"
}

ecosystems_load_ecosystems "$SHELLOPS_DIR/lib"
