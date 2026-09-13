#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/kinds/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh"

: <<'DOC'
The ecosystems a repository is written in, as the manifest declares them once
under `ecosystems` (ADR 000006), and what each does for a release (ADR
000008). A release names no language: it asks every declared ecosystem to
write the version into its own files and to say which files that was.

An ecosystem's release adaptor is a plugin of kind release (lib/kinds/api.sh
says how a kind loads), a file named <id>.release.op.sh in the ecosystem's
own module defining @release.<id>() with these roles:

  @summary                  The ecosystem in one line.
  @sync_version <version>   Writes the version into the ecosystem's files,
                            refreshing any lockfile and provisioning its own
                            toolchain.
  @version_files            The files that sync writes, as a struct array, so
                            a release commit names exactly them.

ADR 000008 also names @schema, @defaults and @version; nothing calls them
yet, and an adaptor may leave them out until something does.

A manifest declaring an id no adaptor is registered under is refused before
anything is written or read. Importing this module loads every adaptor under
lib/.
DOC

__ecosystems__ROLES="summary schema defaults version sync_version version_files"
__ecosystems__REQUIRED="sync_version version_files"

: <<'DOC'
Loads and registers the adaptor <id>, whose plugin file has been imported.
See kinds_load.
DOC
ecosystems_load() {
  kinds_load release "$1" "$__ecosystems__ROLES" "$__ecosystems__REQUIRED"
}

: <<'DOC'
Finds and loads every adaptor under <root>. See kinds_scan.
DOC
ecosystems_load_adaptors() {
  kinds_scan release "$1" "$__ecosystems__ROLES" "$__ecosystems__REQUIRED"
}

: <<'DOC'
Prints the ids of every registered adaptor, as a struct array, in load
order.
DOC
ecosystems_names() {
  kinds_names release
}

: <<'DOC'
Prints the ids the manifest declares, as a struct array sorted by id; empty
for a manifest declaring none.

  ecosystems_declared  ->  ["cargo"]
DOC
ecosystems_declared() {
  @keys "$(manifest_get ecosystems)"
}

: <<'DOC'
Writes version $1 into every declared ecosystem's files. Non-zero when a
declared ecosystem has no adaptor or its sync fails.
DOC
ecosystems_sync_version() {
  __ecosystems__require_adaptors || return 1
  @foreach __ecosystems__sync_one "$(ecosystems_declared)" "$1"
}

: <<'DOC'
@foreach callback: writes version $2 through the wrapped ecosystem $1.
DOC
__ecosystems__sync_one() {
  kinds_call release "$(@unwrap "$1")" sync_version "$2"
}

: <<'DOC'
Prints the files every declared ecosystem's sync writes, as one array, the
ecosystems sorted by id; empty for a manifest declaring none. Non-zero when a
declared ecosystem has no adaptor.

  ecosystems_version_files  ->  ["engine/Cargo.lock", "/p/engine/Cargo.toml"]
DOC
ecosystems_version_files() {
  __ecosystems__require_adaptors || return 1
  @reduce __ecosystems__append_files "$(ecosystems_declared)" "$(@arr)"
}

: <<'DOC'
@reduce callback: the files of the wrapped ecosystem $2 appended to the
accumulator $1.
DOC
__ecosystems__append_files() {
  @concat "$1" "$(kinds_call release "$(@unwrap "$2")" version_files)"
}

: <<'DOC'
Succeeds quietly when every declared ecosystem has a registered adaptor;
otherwise names the first that has none, and the adaptors there are, and
returns 1 before any role runs.
DOC
__ecosystems__require_adaptors() {
  @foreach __ecosystems__require_one "$(ecosystems_declared)"
}

: <<'DOC'
@foreach callback: fails when the wrapped ecosystem $1 has no registered
adaptor. See kinds_require_known.
DOC
__ecosystems__require_one() {
  kinds_require_known release "$(@unwrap "$1")"
}

ecosystems_load_adaptors "$SHELLOPS_DIR/lib"
