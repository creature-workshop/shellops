# lib/cargo/api.sh (module)

Cargo workspace and manifest management.

Provides introspection (metadata, crate lookup, version reading),
version management (set/sync versions), dependency helpers, and
workspace-aware publishing with topological ordering.

## Public functions

### `cargo__bin_name_is_valid`

Print true when $1 is a name cargo accepts for a binary target -- letters,
digits, hyphen and underscore only -- and false otherwise. The whole value is
judged at once, so a name with an embedded newline is rejected rather than
matched line by line. A leading hyphen is rejected too: cargo would read such
a name as a flag, not a target.

  cargo__bin_name_is_valid api-v2  ->  true
  cargo__bin_name_is_valid -api    ->  false

### `cargo__metadata`

*Undocumented.*

### `cargo__workspace_root`

Returns the workspace root directory.

  cargo__workspace_root
  cargo__workspace_root "./backend/Cargo.toml"

### `cargo__workspace_toml`

Returns the absolute path to the workspace root Cargo.toml.

  cargo__workspace_toml
  cargo__workspace_toml "./backend/Cargo.toml"

### `cargo__workspace_member_names`

Returns a struct array of the package names of every member of the workspace
rooted at the given manifest. `cargo -p NAME` resolves only against members, so
callers filter package names through this before handing them to cargo.

  cargo__workspace_member_names
  cargo__workspace_member_names "./engine/Cargo.toml"

### `cargo__find_crate`

Finds the absolute path to a crate's directory by package name.

  cargo__find_crate "blizz"
  cargo__find_crate "blizz" "./backend/Cargo.toml"

### `cargo__package_for_file`

Echoes the cargo package name owning a file by walking up from the file's
directory to the nearest ancestor Cargo.toml that declares a [package] name.
The walk stops at $PROJ so it never escapes the repo. Echoes "" when no
owning manifest is found.

  $1  file path, relative to $PROJ

  cargo__package_for_file "engine/cache/src/lib.rs"  # -> "opcache"

### `cargo__get_crate_version`

Gets the version of a crate by package name. If no name is given,
returns the version of the first package in the workspace.

  cargo__get_crate_version "blizz"
  cargo__get_crate_version "blizz" "./backend/Cargo.toml"

### `cargo__set_crate_version`

Sets the version for a specific crate and updates the lockfile. Detects
whether the crate uses workspace-inherited versioning and updates the
correct Cargo.toml accordingly.

  cargo__set_crate_version "mypackage" "1.2.3"
  cargo__set_crate_version "mypackage" "1.2.3" "./backend/Cargo.toml"

### `cargo__set_workspace_version`

Sets the workspace-level version directly (in [workspace.package]).

  cargo__set_workspace_version "1.2.3"
  cargo__set_workspace_version "1.2.3" "./backend/Cargo.toml"

### `cargo__has_dep`

Prints the struct boolean for whether <dep_name> appears as a key under any
[*dependencies*] section of <cargo_toml>.

  if @is_true "$(cargo__has_dep "Cargo.toml" "serde")"; then ... fi

### `cargo__set_dep_version`

For an inline table dep with path = ..., ensures version = "=<ver>" is
present and correct. Scopes to any [*dependencies*] section.

  cargo__set_dep_version "Cargo.toml" "blizz-derive" "2.0.1"

### `cargo__set_workspace_dep_version`

Same as cargo__set_dep_version but scoped to [workspace.dependencies] only.

  cargo__set_workspace_dep_version "Cargo.toml" "blizz-derive" "2.0.1"

### `cargo__workspace_inject_dep_registry`

Injects registry = "<name>" into all internal path dep specs across a workspace.
Operates on the files in-place — intended for use on a disposable temp copy.

  cargo__workspace_inject_dep_registry "internal" "./Cargo.toml"

### `cargo__workspace_get_internal_deps`

Returns a JSON array of internal path dependencies in the workspace.
Each entry is: { "consumer": "<manifest_path>", "dep": "<package_name>" }

Only includes deps where both consumer and dep are workspace members.

  cargo__workspace_get_internal_deps
  cargo__workspace_get_internal_deps "./backend/Cargo.toml"

### `cargo__workspace_sync_versions`

Ensures every internal path dep has version = "=<version>".
Handles both [workspace.dependencies] entries and inline path deps.

  cargo__workspace_sync_versions "1.2.3"
  cargo__workspace_sync_versions "1.2.3" "./backend/Cargo.toml"

### `cargo__workspace_sync_manifests`

Returns the manifests a workspace version sync writes, as an array of paths:
the workspace Cargo.toml plus every member manifest that pins an internal
path dep. A commit carrying a workspace sync names exactly this set.

  cargo__workspace_sync_manifests
  cargo__workspace_sync_manifests "./backend/Cargo.toml"

### `cargo__workspace_get_publishable_count`

Returns the number of publishable workspace members (those without
publish = false or publish = []).

  cargo__workspace_get_publishable_count
  cargo__workspace_get_publishable_count "./backend/Cargo.toml"

### `cargo__workspace_get_publishable_members`

Returns a JSON array of publishable workspace member package names.
Excludes members that opt out via `publish = false` or `publish = []`.

Order is whatever cargo metadata returns — `cargo publish --workspace`
resolves topological order itself, so callers should not depend on it.

  cargo__workspace_get_publishable_members
  cargo__workspace_get_publishable_members "./backend/Cargo.toml"

### `cargo__workspace_validate_versions`

Validates that all internal path deps have the correct version pin.
Returns 0 if valid, 1 if violations found (prints errors to stderr).

  cargo__workspace_validate_versions "1.2.3"
  cargo__workspace_validate_versions "1.2.3" "./backend/Cargo.toml"

### `cargo__workspace_publish`

Publishes all workspace members via `cargo publish --workspace` (Cargo 1.90+).
A single crate takes the same path as a workspace. Internal dep versions are
validated first, and already-published members are excluded, so a retry after
a partial failure picks up where it stopped.

With --confidence-gate, every version goes to --internal-registry from a
sandbox copy, with --no-verify, when CARGO_REGISTRIES_<REGISTRY>_TOKEN is set;
versions at or above the gate go to crates.io as well, verified in full.
Without it, publishes go to --registry or the default.

The job's own directories under the workspace -- the cargo and rustup homes
and the ops cache -- never fail cargo's clean-tree check or ride along in
the crate.

Usage:
  cargo__workspace_publish "1.2.3" [--registry <name>] [--dry-run] \
    [--confidence-gate <ch>] [--internal-registry <name>]

## Private functions

- `__cargo__resolve_manifest_path`
- `__cargo__find_nearest_manifest`
- `__cargo__match_crate_name`
- `__cargo__update_lockfile`
- `__cargo__uses_workspace_version`
- `__cargo__read_workspace_package_version`
- `__cargo__set_dep_field_in_section`
- `__cargo__inject_one_dep_registry`
- `__cargo__sync_one_dep`
- `__cargo__sync_workspace_deps_section`
- `__cargo__sync_ws_dep_entry`
- `__cargo__sync_dep_version_in_file`
- `__cargo__validate_one_dep`
- `__cargo__relative_under`
- `__cargo__job_homes_under`
- `__cargo__exclude_job_homes`
- `__cargo__exclude_one_home`
- `__cargo__tar_argv_without_job_homes`
- `__cargo__copy_tree_without_job_homes`
- `__cargo__internal_registry_token_var`
- `__cargo__internal_registry_token`
- `__cargo__publish_to_internal`
- `__cargo__publish_to_crates_io`
- `__cargo__dual_publish`
- `__cargo__collect_publish_excludes`
- `__cargo__classify_member`
- `__cargo__run_workspace_publish`
- `__cargo__is_already_published`

## Constants and variables

### `CARGO_MANIFEST_FILE` (public constant)

The file cargo steers a crate by; paths into a crate default to it.

