#!/bin/sh

import "$SHELLOPS_DIR/lib/ecosystems/api.sh"

: <<'MODULE'
The files a release rewrites: the lock, which carries the release record
(ADR 000049), and every version file the declared ecosystems name. The
release commit names exactly this set, and a branch move vouches for a
rewritten version record by the same set (ADR 000044), so the set is
defined once, here, for both. A file joins it only by an ADR.
MODULE

# CONST: The lock, where the release record lives, relative to the repository's root.
__releases__files__LOCK='.ops/lock'

: <<'PUB_FUN'
Returns the files a release writes, as an array of paths: the lock, then
every version file the declared ecosystems name.

  releases__release_files  ->  [".ops/lock"]                       none declared
  releases__release_files  ->  [".ops/lock", "engine/Cargo.lock", "/p/engine/Cargo.toml"]

The release commit names exactly this set. Committing --all would run git add -A
and sweep whatever the job left untracked in the tree, such as the toolchain
it provisioned to run the sync, into the release.
PUB_FUN
releases__release_files() {
  __releases__release_files__ecosystems="$(ecosystems__version_files)" || return 1

  @concat "$(@arr "$__releases__files__LOCK")" "$__releases__release_files__ecosystems"
}
