# lib/cargo/fixtures.sh (fragment)

The on-disk cargo shapes a test needs standing up before it can assert
anything.

A fixture is domain knowledge -- what a crate looks like on disk, and what has
to be there alongside it for a case to mean something -- so it belongs to the
module that owns the domain rather than to whichever suite needed it first. It
sits beside api.sh instead of inside it so importing the cargo module does not
hand production code a set of fixtures.

Nothing here knows what runs it: paths are given, not read out of a harness
variable, and results come back as structs.

## Public functions

### `cargo__fixture_crate_repo`

Builds a bare origin and a working clone holding a seeded crate under <dir>, and
prints their paths as .origin and .work.

<crate> is the crate's directory within the clone, and defaults to its root. A
nested crate gets the root's own Cargo.toml and Cargo.lock as well, so a case
about which pair a sync touches has both pairs to distinguish.

The clone is committed and pushed, so it stands on main at the origin's tip with
a clean tree.

Usage: cargo__fixture_crate_repo <dir> [<crate>]

### `cargo__fixture_crate_files`

Writes a versioned Cargo.toml and Cargo.lock at <dir>, creating it if it is not
there. <version> defaults to 1.2.3.

The pair is what a crate is for the purposes of a version sync: one file the
writer edits and one the lock refresh rewrites beside it.

Usage: cargo__fixture_crate_files <dir> [<version>]

### `cargo__fixture_package`

Writes a crate at <dir> whose Cargo.toml declares [package] name <name> (which
need not equal the directory name), plus a source file under <dir>/src -- the
shape crate discovery and package lookups resolve against.

Usage: cargo__fixture_package <dir> <name>

### `cargo__fixture_workspace`

Writes a workspace root at <dir> whose Cargo.toml lists <member>... as members
and declares each of them under [workspace.dependencies] by its path, the way
a workspace lets a member depend on a sibling with `workspace = true`.

Usage: cargo__fixture_workspace <dir> <member>...

### `cargo__fixture_dependencies`

Appends a [<section>] table holding <line>... to the Cargo.toml at <dir>, so a
crate written by cargo__fixture_package gains dependencies:

    cargo__fixture_dependencies "$dir/b" dependencies 'a = { workspace = true }'
    cargo__fixture_dependencies "$dir/c" dev-dependencies 'a = { path = "../a" }'

Usage: cargo__fixture_dependencies <dir> <section> <line>...

### `cargo__fixture_write_version`

Writes <version> into <manifest> the way the cargo writer would, so a stubbed
write leaves the crate genuinely modified.

Usage: cargo__fixture_write_version <version> [<manifest>]

### `cargo__fixture_lock_beside`

Refreshes the lockfile beside <manifest>, the file `cargo update` writes.

Usage: cargo__fixture_lock_beside <manifest>

## Private functions

- `__cargo__fixture__quoted_list`

