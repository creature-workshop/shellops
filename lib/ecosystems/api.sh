#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/cargo/release.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh"

: <<'DOC'
The ecosystems a repository is written in, as the manifest declares them once
under `ecosystems` (ADR 000006), and the release roles each answers (ADR
000008). A release names no language: it asks every declared ecosystem to
write the version into its own files and to say which files that was.

An ecosystem <id> answers a role through the function <id>_release_<role>,
defined in the ecosystem's own module, which this library imports:

  <id>_release_sync_version <version>   write the version into the ecosystem's
                                        files, refreshing any lockfile
  <id>_release_version_files            the files that sync writes, as an array

A manifest declaring an id that answers either role with no function is
refused before anything is written or read.
DOC

: <<'DOC'
Prints the ids the manifest declares, as a struct array sorted by id; empty
for a manifest declaring none.

  ecosystems_declared  ->  ["cargo"]
DOC
ecosystems_declared() {
  @keys "$(manifest_get ecosystems)"
}

: <<'DOC'
Writes version $1 into every declared ecosystem's files. Non-zero when an
ecosystem has no adaptor or its sync fails.
DOC
ecosystems_sync_version() {
  __ecosystems__require_adaptors || return 1
  @foreach __ecosystems__sync_one "$(ecosystems_declared)" "$1"
}

: <<'DOC'
@foreach callback: writes version $2 through the wrapped ecosystem $1.
DOC
__ecosystems__sync_one() {
  __ecosystems__call "$(@unwrap "$1")" sync_version "$2"
}

: <<'DOC'
Prints the files every declared ecosystem's sync writes, as one array, the
ecosystems sorted by id; empty for a manifest declaring none.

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
  @concat "$1" "$(__ecosystems__call "$(@unwrap "$2")" version_files)"
}

: <<'DOC'
Succeeds quietly when every declared ecosystem answers both roles; otherwise
names the first function missing and returns 1, before any role runs.
DOC
__ecosystems__require_adaptors() {
  @foreach __ecosystems__require_one "$(ecosystems_declared)"
}

: <<'DOC'
@foreach callback: fails, naming the function, when the wrapped ecosystem $1
answers a role with no function.
DOC
__ecosystems__require_one() {
  __ecosystems__require_one__id="$(@unwrap "$1")"
  __ecosystems__assert_answers "$__ecosystems__require_one__id" sync_version || return 1
  __ecosystems__assert_answers "$__ecosystems__require_one__id" version_files || return 1
}

: <<'DOC'
Fails, naming the function it looked for, when the ecosystem <id> answers
<role> with no function.
DOC
__ecosystems__assert_answers() {
  __ecosystems__assert_answers__fn="$(__ecosystems__fn "$1" "$2")"
  if command -v "$__ecosystems__assert_answers__fn" >/dev/null 2>&1; then
    return 0
  fi

  error "No release adaptor for the ecosystem the manifest declares: ${__ecosystems__assert_answers__fn} is not defined."
  return 1
}

: <<'DOC'
Prints the name of the function that is <role> for the ecosystem <id>.

  __ecosystems__fn cargo sync_version  ->  cargo_release_sync_version
DOC
__ecosystems__fn() {
  printf '%s_release_%s\n' "$1" "$2"
}

: <<'DOC'
Calls the role <role> of the ecosystem <id> with the arguments after them,
returning what it returns. The caller has checked the ecosystem answers it.

Usage: __ecosystems__call <id> <role> [args...]
DOC
__ecosystems__call() {
  __ecosystems__call__fn="$(__ecosystems__fn "$1" "$2")"
  shift 2

  "$__ecosystems__call__fn" "$@"
}
