#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/rustup/api.sh" \
  "$SHELLOPS_DIR/lib/self/api.sh" \
  "$SHELLOPS_DIR/lib/toml/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
Cargo workspace and manifest management.

Provides introspection (metadata, crate lookup, version reading),
version management (set/sync versions), dependency helpers, and
workspace-aware publishing with topological ordering.
MODULE

# PUB_CONST: The file cargo steers a crate by; paths into a crate default to it.
CARGO_MANIFEST_FILE='Cargo.toml'

: <<'PUB_FUN'
Print true when $1 is a name cargo accepts for a binary target -- letters,
digits, hyphen and underscore only -- and false otherwise. The whole value is
judged at once, so a name with an embedded newline is rejected rather than
matched line by line. A leading hyphen is rejected too: cargo would read such
a name as a flag, not a target.

  cargo_bin_name_is_valid api-v2  ->  true
  cargo_bin_name_is_valid -api    ->  false
PUB_FUN
cargo_bin_name_is_valid() {
  case "$1" in
    '' | -* | *[!A-Za-z0-9_-]*) @false ;;
    *) @true ;;
  esac
}

: <<'FUN'
Returns the full cargo metadata JSON (no deps). Accepts an explicit
manifest path, or auto-detects from $PROJ by searching at, above, and
below the project root.

  json="$(cargo_metadata)"
  json="$(cargo_metadata "./backend/Cargo.toml")"
FUN
__cargo__resolve_manifest_path() {
  if [ $# -eq 0 ] || [ -z "${1-}" ]; then
    __cargo__find_nearest_manifest
    return $?
  fi

  __cargo__resolve_manifest_path__path="$1"

  case "$__cargo__resolve_manifest_path__path" in
    /*) ;;
    *)
      __cargo__resolve_manifest_path__base="${PROJ:-${PWD:-.}}"
      __cargo__resolve_manifest_path__path="$__cargo__resolve_manifest_path__base/$__cargo__resolve_manifest_path__path"
      ;;
  esac

  if [ ! -f "$__cargo__resolve_manifest_path__path" ]; then
    error "Cargo manifest not found: $__cargo__resolve_manifest_path__path"
    return 1
  fi

  echo "$__cargo__resolve_manifest_path__path"
}

cargo_metadata() {
  __cargo__metadata__manifest_path="$(__cargo__resolve_manifest_path "$@")" || return 1

  if ! command -v cargo >/dev/null 2>&1; then
    error "cargo not found on PATH; run 'ops install' to provision the rust toolchain (or rustup_prepare_cargo in-process) first"
    return 1
  fi

  if ! __cargo__metadata__output="$(
    cargo metadata --format-version 1 --no-deps --manifest-path "$__cargo__metadata__manifest_path" 2>&1
  )"; then
    __cargo__metadata__last_line="$(printf '%s\n' "$__cargo__metadata__output" | tail -n1)"
    error "cargo metadata failed for ${__cargo__metadata__manifest_path}: ${__cargo__metadata__last_line}"
    return 1
  fi

  echo "$__cargo__metadata__output"
}

__cargo__find_nearest_manifest() {
  __cargo__find_nearest__proj="${PROJ:-${PWD:-.}}"

  if [ -f "$__cargo__find_nearest__proj/$CARGO_MANIFEST_FILE" ]; then
    echo "$__cargo__find_nearest__proj/$CARGO_MANIFEST_FILE"
    return
  fi

  __cargo__find_nearest__dir="$__cargo__find_nearest__proj"
  while [ "$__cargo__find_nearest__dir" != "/" ]; do
    __cargo__find_nearest__dir="$(dirname "$__cargo__find_nearest__dir")"
    if [ -f "$__cargo__find_nearest__dir/$CARGO_MANIFEST_FILE" ]; then
      echo "$__cargo__find_nearest__dir/$CARGO_MANIFEST_FILE"
      return
    fi
  done

  __cargo__find_nearest__found="$(find "$__cargo__find_nearest__proj" -maxdepth 3 -name "$CARGO_MANIFEST_FILE" -not -path "*/target/*" -print -quit 2>/dev/null)"

  if @defined "$__cargo__find_nearest__found"; then
    echo "$__cargo__find_nearest__found"
    return
  fi

  error "no Cargo.toml found at or above $__cargo__find_nearest__proj"
  return 1
}

: <<'PUB_FUN'
Returns the workspace root directory.

  cargo_workspace_root
  cargo_workspace_root "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_root() {
  __cargo__ws_root__metadata="$(cargo_metadata "$@")" || return 1
  __cargo__ws_root__root="$(@get "$__cargo__ws_root__metadata" '.workspace_root')"

  if ! @defined "$__cargo__ws_root__root"; then
    error "cargo metadata did not return workspace_root"
    return 1
  fi

  echo "$__cargo__ws_root__root"
}

: <<'PUB_FUN'
Returns the absolute path to the workspace root Cargo.toml.

  cargo_workspace_toml
  cargo_workspace_toml "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_toml() {
  __cargo__ws_toml__root="$(cargo_workspace_root "$1")" || return 1
  echo "$__cargo__ws_toml__root/$CARGO_MANIFEST_FILE"
}

: <<'PUB_FUN'
Returns a struct array of the package names of every member of the workspace
rooted at the given manifest. `cargo -p NAME` resolves only against members, so
callers filter package names through this before handing them to cargo.

  cargo_workspace_member_names
  cargo_workspace_member_names "./engine/Cargo.toml"
PUB_FUN
cargo_workspace_member_names() {
  __cargo__member_names__manifest_path="${1:-}"

  __cargo__member_names__metadata="$(cargo_metadata "$__cargo__member_names__manifest_path")" || return 1
  __cargo__member_names__packages="$(@get "$__cargo__member_names__metadata" '.packages')"
  @pluck "$__cargo__member_names__packages" '.name'
}

: <<'PUB_FUN'
Finds the absolute path to a crate's directory by package name.

  cargo_find_crate "blizz"
  cargo_find_crate "blizz" "./backend/Cargo.toml"
PUB_FUN
cargo_find_crate() {
  __cargo__find_crate__name="$1"
  __cargo__find_crate__manifest_path="${2:-}"

  __cargo__find_crate__metadata="$(cargo_metadata "$__cargo__find_crate__manifest_path")"
  __cargo__find_crate__packages="$(@get "$__cargo__find_crate__metadata" '.packages')"
  __cargo__find_crate__pkg="$(@find __cargo__match_crate_name "$__cargo__find_crate__packages" "$__cargo__find_crate__name")"

  if ! @defined "$__cargo__find_crate__pkg"; then
    error "crate '$__cargo__find_crate__name' not found in workspace"
    return 1
  fi

  dirname "$(@get "$__cargo__find_crate__pkg" '.manifest_path')"
}

__cargo__match_crate_name() {
  __cargo__match_crate_name__element="$1"
  __cargo__match_crate_name__target="$2"
  [ "$(@get "$__cargo__match_crate_name__element" '.name')" = "$__cargo__match_crate_name__target" ]
}

: <<'PUB_FUN'
Echoes the cargo package name owning a file by walking up from the file's
directory to the nearest ancestor Cargo.toml that declares a [package] name.
The walk stops at $PROJ so it never escapes the repo. Echoes "" when no
owning manifest is found.

  $1  file path, relative to $PROJ

  cargo_package_for_file "engine/cache/src/lib.rs"  # -> "opcache"
PUB_FUN
cargo_package_for_file() {
  __cargo__package_for_file__dir="$(dirname "$PROJ/$1")"

  while :; do
    __cargo__package_for_file__manifest="$__cargo__package_for_file__dir/$CARGO_MANIFEST_FILE"
    if [ -f "$__cargo__package_for_file__manifest" ]; then
      __cargo__package_for_file__name="$(toml_get "$__cargo__package_for_file__manifest" package name)"
      if @defined "$__cargo__package_for_file__name"; then
        printf '%s' "$__cargo__package_for_file__name"
        return 0
      fi
    fi

    if [ "$__cargo__package_for_file__dir" = "$PROJ" ] || [ "$__cargo__package_for_file__dir" = "/" ]; then
      break
    fi
    __cargo__package_for_file__dir="$(dirname "$__cargo__package_for_file__dir")"
  done

  printf ''
}

: <<'PUB_FUN'
Gets the version of a crate by package name. If no name is given,
returns the version of the first package in the workspace.

  cargo_get_crate_version "blizz"
  cargo_get_crate_version "blizz" "./backend/Cargo.toml"
PUB_FUN
cargo_get_crate_version() {
  __cargo__get_ver__name="${1:-}"
  __cargo__get_ver__manifest_path="${2:-}"

  __cargo__get_ver__metadata="$(cargo_metadata "$__cargo__get_ver__manifest_path")"
  __cargo__get_ver__packages="$(@get "$__cargo__get_ver__metadata" '.packages')"

  if [ -z "$__cargo__get_ver__name" ]; then
    @get "$__cargo__get_ver__metadata" '.packages[0].version'
    return
  fi

  __cargo__get_ver__pkg="$(@find __cargo__match_crate_name "$__cargo__get_ver__packages" "$__cargo__get_ver__name")"

  if ! @defined "$__cargo__get_ver__pkg"; then
    error "crate '$__cargo__get_ver__name' not found in workspace"
    return 1
  fi

  @get "$__cargo__get_ver__pkg" '.version'
}

: <<'PUB_FUN'
Sets the version for a specific crate and updates the lockfile. Detects
whether the crate uses workspace-inherited versioning and updates the
correct Cargo.toml accordingly.

  cargo_set_crate_version "mypackage" "1.2.3"
  cargo_set_crate_version "mypackage" "1.2.3" "./backend/Cargo.toml"
PUB_FUN
cargo_set_crate_version() {
  __cargo__set_ver__package_name="$1"
  __cargo__set_ver__version="$2"
  __cargo__set_ver__manifest_path="${3:-}"

  __cargo__set_ver__crate_dir="$(cargo_find_crate "$__cargo__set_ver__package_name" "$__cargo__set_ver__manifest_path")"
  __cargo__set_ver__cargo_toml="${__cargo__set_ver__crate_dir}/$CARGO_MANIFEST_FILE"

  if __cargo__uses_workspace_version "$__cargo__set_ver__cargo_toml"; then
    cargo_set_workspace_version "$__cargo__set_ver__version" "$__cargo__set_ver__manifest_path"
    return
  fi

  __cargo__set_ver__old_version="$(cargo_get_crate_version "$__cargo__set_ver__package_name" "$__cargo__set_ver__manifest_path")"

  if [ "$__cargo__set_ver__old_version" = "$__cargo__set_ver__version" ]; then
    log "already at version '$__cargo__set_ver__version'"
    return 0
  fi

  toml_replace "$__cargo__set_ver__cargo_toml" "package" "version" "$__cargo__set_ver__old_version" "$__cargo__set_ver__version"
  __cargo__update_lockfile "$__cargo__set_ver__cargo_toml" "$__cargo__set_ver__package_name" "$__cargo__set_ver__version"
  log "Updated ${__cargo__set_ver__cargo_toml} to '$__cargo__set_ver__version'"
}

__cargo__update_lockfile() {
  __cargo__update_lock__manifest="$1"
  __cargo__update_lock__package="$2"
  __cargo__update_lock__version="$3"
  cargo update --manifest-path "$__cargo__update_lock__manifest" --package "$__cargo__update_lock__package" --precise "$__cargo__update_lock__version"
}

: <<'PUB_FUN'
Sets the workspace-level version directly (in [workspace.package]).

  cargo_set_workspace_version "1.2.3"
  cargo_set_workspace_version "1.2.3" "./backend/Cargo.toml"
PUB_FUN
cargo_set_workspace_version() {
  __cargo__set_ws_ver__version="$1"
  __cargo__set_ws_ver__manifest_path="${2:-}"

  __cargo__set_ws_ver__workspace_toml="$(cargo_workspace_toml "$__cargo__set_ws_ver__manifest_path")" || return 1
  __cargo__set_ws_ver__old_version="$(__cargo__read_workspace_package_version "$__cargo__set_ws_ver__workspace_toml")"

  if [ "$__cargo__set_ws_ver__old_version" = "$__cargo__set_ws_ver__version" ]; then
    log "workspace already at version '$__cargo__set_ws_ver__version'"
    return 0
  fi

  toml_replace "$__cargo__set_ws_ver__workspace_toml" "workspace.package" "version" "$__cargo__set_ws_ver__old_version" "$__cargo__set_ws_ver__version"
  log "Updated workspace version in ${__cargo__set_ws_ver__workspace_toml} to '$__cargo__set_ws_ver__version'"

  cargo_workspace_sync_versions "$__cargo__set_ws_ver__version" "$__cargo__set_ws_ver__manifest_path"
}

__cargo__uses_workspace_version() {
  __cargo__uses_ws_ver__cargo_toml="$1"
  grep -q 'version\.workspace\s*=\s*true' "$__cargo__uses_ws_ver__cargo_toml" 2>/dev/null
}

__cargo__read_workspace_package_version() {
  __cargo__read_ws_ver__version="$(toml_get "$1" "workspace.package" "version")"
  echo "${__cargo__read_ws_ver__version:-0.0.0}"
}

: <<'PUB_FUN'
Prints the struct boolean for whether <dep_name> appears as a key under any
[*dependencies*] section of <cargo_toml>.

  if @is_true "$(cargo_has_dep "Cargo.toml" "serde")"; then ... fi
PUB_FUN
cargo_has_dep() {
  @succeeds awk -f "$SHELLOPS_DIR/lib/cargo/has_dep.awk" -v dep="$2" "$1"
}

: <<'PUB_FUN'
For an inline table dep with path = ..., ensures version = "=<ver>" is
present and correct. Scopes to any [*dependencies*] section.

  cargo_set_dep_version "Cargo.toml" "blizz-derive" "2.0.1"
PUB_FUN
cargo_set_dep_version() {
  __cargo__set_dep_ver__file="$1"
  __cargo__set_dep_ver__dep_name="$2"
  __cargo__set_dep_ver__version="$3"
  __cargo__set_dep_field_in_section "$__cargo__set_dep_ver__file" "$__cargo__set_dep_ver__dep_name" "version" "\"=${__cargo__set_dep_ver__version}\""
}

: <<'PUB_FUN'
Same as cargo_set_dep_version but scoped to [workspace.dependencies] only.

  cargo_set_workspace_dep_version "Cargo.toml" "blizz-derive" "2.0.1"
PUB_FUN
cargo_set_workspace_dep_version() {
  __cargo__set_ws_dep_ver__file="$1"
  __cargo__set_ws_dep_ver__dep_name="$2"
  __cargo__set_ws_dep_ver__version="$3"
  __cargo__set_dep_field_in_section "$__cargo__set_ws_dep_ver__file" "$__cargo__set_ws_dep_ver__dep_name" "version" "\"=${__cargo__set_ws_dep_ver__version}\"" "workspace.dependencies"
}

__cargo__set_dep_field_in_section() {
  __cargo__set_field__file="$1"
  __cargo__set_field__dep_name="$2"
  __cargo__set_field__field="$3"
  __cargo__set_field__value="$4"
  __cargo__set_field__section_pattern="${5:-dependencies}"
  __cargo__set_field__temp_file="${__cargo__set_field__file}.tmp"
  __cargo__set_field__in_section=false

  while IFS= read -r __cargo__set_field__line; do
    if [ "$__cargo__set_field__section_pattern" = "workspace.dependencies" ]; then
      case "$__cargo__set_field__line" in
        "[workspace.dependencies]")
          __cargo__set_field__in_section=true
          ;;
        \[*)
          __cargo__set_field__in_section=false
          ;;
      esac
    else
      case "$__cargo__set_field__line" in
        \[*dependencies*\]*)
          __cargo__set_field__in_section=true
          ;;
        \[*)
          __cargo__set_field__in_section=false
          ;;
      esac
    fi

    if $__cargo__set_field__in_section \
      && printf '%s\n' "$__cargo__set_field__line" | grep -qE "^[[:space:]]*\"?${__cargo__set_field__dep_name}\"?[[:space:]]*=" \
      && printf '%s\n' "$__cargo__set_field__line" | grep -q "path"; then
      __cargo__set_field__line="$(toml_inline_set "$__cargo__set_field__line" "$__cargo__set_field__field" "$__cargo__set_field__value")"
    fi

    echo "$__cargo__set_field__line"
  done < "$__cargo__set_field__file" > "$__cargo__set_field__temp_file"
  mv "$__cargo__set_field__temp_file" "$__cargo__set_field__file"
}

: <<'PUB_FUN'
Injects registry = "<name>" into all internal path dep specs across a workspace.
Operates on the files in-place — intended for use on a disposable temp copy.

  cargo_workspace_inject_dep_registry "internal" "./Cargo.toml"
PUB_FUN
cargo_workspace_inject_dep_registry() {
  __cargo__inject_reg__registry="$1"
  __cargo__inject_reg__manifest_path="${2:-}"
  __cargo__inject_reg__internal_deps="$(cargo_workspace_get_internal_deps "$__cargo__inject_reg__manifest_path")"

  @foreach __cargo__inject_one_dep_registry "$__cargo__inject_reg__internal_deps" "$__cargo__inject_reg__registry"

  log "Injected registry = \"${__cargo__inject_reg__registry}\" into internal dep specs"
}

__cargo__inject_one_dep_registry() {
  __cargo__inject_one_reg__element="$1"
  __cargo__inject_one_reg__registry="$2"
  @let "$__cargo__inject_one_reg__element" __cargo__inject_one_dep_registry__ consumer dep
  __cargo__inject_one_reg__consumer="$__cargo__inject_one_dep_registry__consumer"
  __cargo__inject_one_reg__dep="$__cargo__inject_one_dep_registry__dep"
  @unlet __cargo__inject_one_dep_registry__ consumer dep
  __cargo__set_dep_field_in_section "$__cargo__inject_one_reg__consumer" "$__cargo__inject_one_reg__dep" "registry" "\"${__cargo__inject_one_reg__registry}\""
}

: <<'PUB_FUN'
Returns a JSON array of internal path dependencies in the workspace.
Each entry is: { "consumer": "<manifest_path>", "dep": "<package_name>" }

Only includes deps where both consumer and dep are workspace members.

  cargo_workspace_get_internal_deps
  cargo_workspace_get_internal_deps "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_get_internal_deps() {
  __cargo__get_int_deps__manifest_path="${1:-}"

  __cargo__get_int_deps__metadata="$(cargo_metadata "$__cargo__get_int_deps__manifest_path")"
  @jq "$SHELLOPS_DIR/lib/cargo/get_internal_deps.jq" "$__cargo__get_int_deps__metadata"
}

: <<'PUB_FUN'
Ensures every internal path dep has version = "=<version>".
Handles both [workspace.dependencies] entries and inline path deps.

  cargo_workspace_sync_versions "1.2.3"
  cargo_workspace_sync_versions "1.2.3" "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_sync_versions() {
  __cargo__sync_ver__version="$1"
  __cargo__sync_ver__manifest_path="${2:-}"

  __cargo__sync_ver__internal_deps="$(cargo_workspace_get_internal_deps "$__cargo__sync_ver__manifest_path")"
  __cargo__sync_ver__workspace_toml="$(cargo_workspace_toml "$__cargo__sync_ver__manifest_path")" || return 1

  __cargo__sync_workspace_deps_section "$__cargo__sync_ver__workspace_toml" "$__cargo__sync_ver__version" "$__cargo__sync_ver__manifest_path"
  @foreach __cargo__sync_one_dep "$__cargo__sync_ver__internal_deps" "$__cargo__sync_ver__version"

  log "Internal dep versions synced to '=${__cargo__sync_ver__version}'"
}

__cargo__sync_one_dep() {
  __cargo__sync_one_dep__element="$1"
  __cargo__sync_one_dep__version="$2"
  @let "$__cargo__sync_one_dep__element" __cargo__sync_one_dep__ consumer dep
  __cargo__sync_dep_version_in_file "$__cargo__sync_one_dep__consumer" "$__cargo__sync_one_dep__dep" "$__cargo__sync_one_dep__version"
  __cargo__sync_one_dep__status=$?
  @unlet __cargo__sync_one_dep__ consumer dep
  return "$__cargo__sync_one_dep__status"
}

: <<'PUB_FUN'
Returns the manifests a workspace version sync writes, as an array of paths:
the workspace Cargo.toml plus every member manifest that pins an internal
path dep. A commit carrying a workspace sync names exactly this set.

  cargo_workspace_sync_manifests
  cargo_workspace_sync_manifests "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_sync_manifests() {
  __cargo__sync_manifests__workspace_toml="$(cargo_workspace_toml "${1:-}")" || return 1
  __cargo__sync_manifests__internal_deps="$(cargo_workspace_get_internal_deps "${1:-}")" || return 1
  __cargo__sync_manifests__consumers="$(@pluck "$__cargo__sync_manifests__internal_deps" '.consumer')"

  @unique "$(@concat \
    "$(@arr "$__cargo__sync_manifests__workspace_toml")" \
    "$__cargo__sync_manifests__consumers"
  )"
}

__cargo__sync_workspace_deps_section() {
  __cargo__sync_ws_deps__cargo_toml="$1"
  __cargo__sync_ws_deps__version="$2"
  __cargo__sync_ws_deps__manifest_path="${3:-}"

  [ ! -f "$__cargo__sync_ws_deps__cargo_toml" ] && return

  __cargo__sync_ws_deps__internal_deps="$(cargo_workspace_get_internal_deps "$__cargo__sync_ws_deps__manifest_path")"
  @foreach __cargo__sync_ws_dep_entry "$__cargo__sync_ws_deps__internal_deps" "$__cargo__sync_ws_deps__cargo_toml" "$__cargo__sync_ws_deps__version"
}

__cargo__sync_ws_dep_entry() {
  __cargo__sync_ws_dep_entry__element="$1"
  __cargo__sync_ws_dep_entry__cargo_toml="$2"
  __cargo__sync_ws_dep_entry__version="$3"
  __cargo__sync_ws_dep_entry__dep_name="$(@get "$__cargo__sync_ws_dep_entry__element" '.dep')"
  cargo_set_workspace_dep_version "$__cargo__sync_ws_dep_entry__cargo_toml" "$__cargo__sync_ws_dep_entry__dep_name" "$__cargo__sync_ws_dep_entry__version"
}

__cargo__sync_dep_version_in_file() {
  __cargo__sync_dep_file__cargo_toml="$1"
  __cargo__sync_dep_file__dep_name="$2"
  __cargo__sync_dep_file__version="$3"

  [ ! -f "$__cargo__sync_dep_file__cargo_toml" ] && return
  @is_true "$(cargo_has_dep "$__cargo__sync_dep_file__cargo_toml" "$__cargo__sync_dep_file__dep_name")" || return 0
  cargo_set_dep_version "$__cargo__sync_dep_file__cargo_toml" "$__cargo__sync_dep_file__dep_name" "$__cargo__sync_dep_file__version"
}

: <<'PUB_FUN'
Returns the number of publishable workspace members (those without
publish = false or publish = []).

  cargo_workspace_get_publishable_count
  cargo_workspace_get_publishable_count "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_get_publishable_count() {
  __cargo__pub_count__manifest_path="${1:-}"

  __cargo__pub_count__metadata="$(cargo_metadata "$__cargo__pub_count__manifest_path")"
  @jq "$SHELLOPS_DIR/lib/cargo/get_publishable_count.jq" "$__cargo__pub_count__metadata"
}

: <<'PUB_FUN'
Returns a JSON array of publishable workspace member package names.
Excludes members that opt out via `publish = false` or `publish = []`.

Order is whatever cargo metadata returns — `cargo publish --workspace`
resolves topological order itself, so callers should not depend on it.

  cargo_workspace_get_publishable_members
  cargo_workspace_get_publishable_members "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_get_publishable_members() {
  __cargo__pub_members__manifest_path="${1:-}"
  __cargo__pub_members__metadata="$(cargo_metadata "$__cargo__pub_members__manifest_path")"
  @jq "$SHELLOPS_DIR/lib/cargo/get_publishable_members.jq" "$__cargo__pub_members__metadata"
}

: <<'PUB_FUN'
Validates that all internal path deps have the correct version pin.
Returns 0 if valid, 1 if violations found (prints errors to stderr).

  cargo_workspace_validate_versions "1.2.3"
  cargo_workspace_validate_versions "1.2.3" "./backend/Cargo.toml"
PUB_FUN
cargo_workspace_validate_versions() {
  __cargo__validate_ver__expected_version="$1"
  __cargo__validate_ver__manifest_path="${2:-}"

  __cargo__validate_ver__internal_deps="$(cargo_workspace_get_internal_deps "$__cargo__validate_ver__manifest_path")"

  __CARGO__VALIDATE_VIOLATIONS=0
  @foreach __cargo__validate_one_dep "$__cargo__validate_ver__internal_deps" "$__cargo__validate_ver__expected_version"

  if [ "$__CARGO__VALIDATE_VIOLATIONS" -gt 0 ]; then
    hint "run \`shell/action cargo sync-version --workspace ${__cargo__validate_ver__expected_version}\`"
    unset __CARGO__VALIDATE_VIOLATIONS
    return 1
  fi
  unset __CARGO__VALIDATE_VIOLATIONS
  return 0
}

__cargo__validate_one_dep() {
  __cargo__validate_one__element="$1"
  __cargo__validate_one__expected_version="$2"
  @let "$__cargo__validate_one__element" __cargo__validate_one_dep__ consumer dep
  __cargo__validate_one__consumer="$__cargo__validate_one_dep__consumer"
  __cargo__validate_one__dep="$__cargo__validate_one_dep__dep"
  @unlet __cargo__validate_one_dep__ consumer dep

  __cargo__validate_one__check_file="$__cargo__validate_one__consumer"
  if grep -qE "${__cargo__validate_one__dep}\.workspace[[:space:]]*=[[:space:]]*true|${__cargo__validate_one__dep}[[:space:]]*=.*workspace[[:space:]]*=[[:space:]]*true" "$__cargo__validate_one__consumer" 2>/dev/null; then
    __cargo__validate_one__ws_root="$(dirname "$__cargo__validate_one__consumer")"
    while [ "$__cargo__validate_one__ws_root" != "/" ]; do
      if grep -q '^\[workspace\]' "${__cargo__validate_one__ws_root}/$CARGO_MANIFEST_FILE" 2>/dev/null; then
        __cargo__validate_one__check_file="${__cargo__validate_one__ws_root}/$CARGO_MANIFEST_FILE"
        break
      fi
      __cargo__validate_one__ws_root="$(dirname "$__cargo__validate_one__ws_root")"
    done
  fi

  if grep -q "${__cargo__validate_one__dep}.*version[[:space:]]*=[[:space:]]*\"=${__cargo__validate_one__expected_version}\"" "$__cargo__validate_one__check_file" 2>/dev/null; then
    return 0
  fi

  __cargo__validate_one__found_version="(missing)"
  __cargo__validate_one__existing="$(grep "${__cargo__validate_one__dep}.*version" "$__cargo__validate_one__check_file" 2>/dev/null | sed -n 's/.*version[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' | head -1)" || true
  if @defined "$__cargo__validate_one__existing"; then
    __cargo__validate_one__found_version="$__cargo__validate_one__existing"
  fi

  error "internal dep '$__cargo__validate_one__dep' in $__cargo__validate_one__check_file has stale version spec"
  log "  found:    version = \"${__cargo__validate_one__found_version}\""
  log "  expected: version = \"=${__cargo__validate_one__expected_version}\""
  __CARGO__VALIDATE_VIOLATIONS=$(( __CARGO__VALIDATE_VIOLATIONS + 1 ))
}

: <<'PUB_FUN'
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
  cargo_workspace_publish "1.2.3" [--registry <name>] [--dry-run] \
    [--confidence-gate <ch>] [--internal-registry <name>]
PUB_FUN
cargo_workspace_publish() {
  __cargo__publish__version="$1"; shift
  __CARGO_PUBLISH_REGISTRY=""
  __CARGO_PUBLISH_DRY_RUN=""
  __CARGO_PUBLISH_MANIFEST=""
  __CARGO_PUBLISH_CONFIDENCE_GATE=""
  __CARGO_PUBLISH_INTERNAL_REGISTRY="internal"
  __CARGO_PUBLISH_NO_VERIFY=""

  while [ $# -gt 0 ]; do
    case "$1" in
      --registry) __CARGO_PUBLISH_REGISTRY="$2"; shift ;;
      --dry-run) __CARGO_PUBLISH_DRY_RUN="--dry-run" ;;
      --cargo-path) __CARGO_PUBLISH_MANIFEST="$2"; shift ;;
      --confidence-gate) __CARGO_PUBLISH_CONFIDENCE_GATE="$2"; shift ;;
      --internal-registry) __CARGO_PUBLISH_INTERNAL_REGISTRY="$2"; shift ;;
    esac
    shift
  done

  if ! cargo_workspace_validate_versions "$__cargo__publish__version" "$__CARGO_PUBLISH_MANIFEST"; then
    error "Internal dep version validation failed. Aborting publish."
    return 1
  fi

  __cargo__exclude_job_homes "$(cargo_workspace_root "$__CARGO_PUBLISH_MANIFEST")"

  if [ -n "$__CARGO_PUBLISH_CONFIDENCE_GATE" ] && [ -z "$__CARGO_PUBLISH_REGISTRY" ]; then
    __cargo__dual_publish "$__cargo__publish__version"
  else
    __cargo__run_workspace_publish "$__cargo__publish__version"
  fi

  unset __CARGO_PUBLISH_REGISTRY __CARGO_PUBLISH_DRY_RUN __CARGO_PUBLISH_MANIFEST \
    __CARGO_PUBLISH_CONFIDENCE_GATE __CARGO_PUBLISH_INTERNAL_REGISTRY __CARGO_PUBLISH_NO_VERIFY \
    __CARGO_PUBLISH_EXCLUDE_ARGS __CARGO_PUBLISH_PENDING
}

: <<'FUN'
Prints <path> relative to <root> when it lies under it, nothing otherwise.

  __cargo__relative_under /p /p/.cargo        ->  .cargo
  __cargo__relative_under /p /home/me/.cargo  ->  (nothing)

args:
  $1  The root
  $2  The path
FUN
__cargo__relative_under() {
  case "$2" in
    "$1"/*) printf '%s\n' "${2#"$1"/}" ;;
  esac
}

: <<'FUN'
Prints the directories a job keeps its own toolchain and tool cache in when
they sit under <root>, one path per line relative to it: the cargo home, the
rustup home and the ops cache. A home outside the root prints nothing, since
cargo never sees it there.

  CARGO_HOME=/p/.cargo RUSTUP_HOME=/p/.rustup PROJ=/p __cargo__job_homes_under /p
    ->  .cargo
        .rustup
        .ops/cache

args:
  $1  The workspace root
FUN
__cargo__job_homes_under() {
  __cargo__job_homes_under__root="$1"
  __cargo__relative_under "$__cargo__job_homes_under__root" "$(rustup_cargo_home)"
  __cargo__relative_under "$__cargo__job_homes_under__root" "$(rustup_home)"
  __cargo__relative_under "$__cargo__job_homes_under__root" "${PROJ:-$__cargo__job_homes_under__root}/.ops/cache"
}

: <<'FUN'
Keeps the job's own directories out of cargo's view of the crate: each path
__cargo__job_homes_under prints goes into the repository's exclude file, which
cargo reads for both its clean-tree check and the files it packages. A
toolchain the job installed into the tree then neither fails the check nor
rides along in the crate. Each path is written once, and a root outside any
repository is left alone.

args:
  $1  The workspace root
FUN
__cargo__exclude_job_homes() {
  __cargo__exclude_job_homes__file="$(git_info_exclude "$1")"
  @defined "$__cargo__exclude_job_homes__file" || return 0

  mkdir -p "$(dirname "$__cargo__exclude_job_homes__file")"
  __cargo__job_homes_under "$1" | {
    while IFS= read -r __cargo__exclude_job_homes__home; do
      __cargo__exclude_one_home "$__cargo__exclude_job_homes__file" "$__cargo__exclude_job_homes__home"
    done
  }
}

: <<'FUN'
Appends the exclude line for one directory to the exclude file <file>,
anchored at the root and matching the directory alone, unless the line is
there already.

args:
  $1  The exclude file
  $2  The directory, relative to the root
FUN
__cargo__exclude_one_home() {
  __cargo__exclude_one_home__line="/$2/"
  if ! grep -qxF "$__cargo__exclude_one_home__line" "$1" 2>/dev/null; then
    printf '%s\n' "$__cargo__exclude_one_home__line" >> "$1"
  fi
}

: <<'FUN'
Prints the tar invocation that copies the tree at <root> for a sandboxed
publish, as a struct array of arguments: the build output, the repository and
the job's own directories under the root are left behind, so the archive
holds the crate alone.

  CARGO_HOME=/p/.cargo __cargo__tar_argv_without_job_homes /p
    ->  ["-C","/p","--exclude=target","--exclude=.git","--exclude=./.cargo","-cf","-","."]

args:
  $1  The workspace root
FUN
__cargo__tar_argv_without_job_homes() {
  __cargo__job_homes_under "$1" | {
    __cargo__tar_argv_without_job_homes__argv="$(@arr -C "$1" --exclude=target --exclude=.git)"
    while IFS= read -r __cargo__tar_argv_without_job_homes__home; do
      __cargo__tar_argv_without_job_homes__argv="$(@push "$__cargo__tar_argv_without_job_homes__argv" "--exclude=./$__cargo__tar_argv_without_job_homes__home")"
    done
    @push "$__cargo__tar_argv_without_job_homes__argv" '.' -cf - .
  }
}

: <<'FUN'
Copies the tree at <root> into <dest> for a sandboxed publish, through the
invocation __cargo__tar_argv_without_job_homes builds.

args:
  $1  The workspace root
  $2  The destination directory
FUN
__cargo__copy_tree_without_job_homes() {
  __cargo__copy_tree_without_job_homes__argv="$(__cargo__tar_argv_without_job_homes "$1")"
  @apply tar "$__cargo__copy_tree_without_job_homes__argv" | tar -C "$2" -xf -
}

: <<'FUN'
Prints the name of the variable that carries the internal registry's token:
CARGO_REGISTRIES_<REGISTRY>_TOKEN, with the registry name upper-cased.

  __cargo__internal_registry_token_var  ->  CARGO_REGISTRIES_INTERNAL_TOKEN
FUN
__cargo__internal_registry_token_var() {
  __cargo__internal_token_var__upper="$(printf '%s' "$__CARGO_PUBLISH_INTERNAL_REGISTRY" | tr '[:lower:]' '[:upper:]')"
  printf 'CARGO_REGISTRIES_%s_TOKEN\n' "$__cargo__internal_token_var__upper"
}

: <<'FUN'
Prints the internal registry's token, or nothing when its variable is unset.
FUN
__cargo__internal_registry_token() {
  __cargo__internal_token__var="$(__cargo__internal_registry_token_var)"
  eval "printf '%s\n' \"\${${__cargo__internal_token__var}:-}\""
}

: <<'FUN'
Publishes every pending workspace member to the internal registry from a
sandbox copy of the workspace whose path dependencies name that registry,
with --no-verify since verification would resolve them from crates.io.

args:
  $1  The version being published
FUN
__cargo__publish_to_internal() {
  __cargo__publish_internal__version="$1"
  __cargo__publish_internal__workspace_root="$(cargo_workspace_root "$__CARGO_PUBLISH_MANIFEST")"

  __cargo__publish_internal__tmpdir="$(mktemp -d)"
  trap 'rm -rf "$__cargo__publish_internal__tmpdir"' EXIT

  log "Creating sandbox copy for internal publish..."
  __cargo__copy_tree_without_job_homes "$__cargo__publish_internal__workspace_root" "$__cargo__publish_internal__tmpdir"

  __cargo__publish_internal__tmp_manifest="$__cargo__publish_internal__tmpdir/$CARGO_MANIFEST_FILE"
  cargo_workspace_inject_dep_registry "$__CARGO_PUBLISH_INTERNAL_REGISTRY" "$__cargo__publish_internal__tmp_manifest"

  log "Publishing to ${__CARGO_PUBLISH_INTERNAL_REGISTRY} registry..."
  __CARGO_PUBLISH_REGISTRY="$__CARGO_PUBLISH_INTERNAL_REGISTRY"
  __CARGO_PUBLISH_NO_VERIFY="--no-verify"
  __cargo__publish_internal__saved_manifest="$__CARGO_PUBLISH_MANIFEST"
  __CARGO_PUBLISH_MANIFEST="$__cargo__publish_internal__tmp_manifest"
  __cargo__run_workspace_publish "$__cargo__publish_internal__version"

  rm -rf "$__cargo__publish_internal__tmpdir"
  trap - EXIT
  __CARGO_PUBLISH_MANIFEST="$__cargo__publish_internal__saved_manifest"
}

: <<'FUN'
Publishes every pending workspace member to crates.io with full verification.

args:
  $1  The version being published
FUN
__cargo__publish_to_crates_io() {
  __CARGO_PUBLISH_REGISTRY="crates-io"
  __CARGO_PUBLISH_NO_VERIFY=""
  __cargo__run_workspace_publish "$1"
}

: <<'FUN'
Publishes to the internal registry when its token is present, then to
crates.io when the version's channel reaches the confidence gate and
CARGO_REGISTRY_TOKEN is present. Each registry is decided on its own: one
whose token is missing is skipped with a warning, so a repo with no internal
registry still reaches crates.io. Fails only when neither token is set, since
then nothing it was asked for can happen.

args:
  $1  The version being published
FUN
__cargo__dual_publish() {
  __cargo__dual_pub__version="$1"
  __cargo__dual_pub__internal_token_var="$(__cargo__internal_registry_token_var)"
  __cargo__dual_pub__internal_token="$(__cargo__internal_registry_token)"

  if ! @defined "$__cargo__dual_pub__internal_token" && [ -z "${CARGO_REGISTRY_TOKEN:-}" ]; then
    error "Neither ${__cargo__dual_pub__internal_token_var} nor CARGO_REGISTRY_TOKEN is set — cannot publish anywhere"
    return 1
  fi

  if @defined "$__cargo__dual_pub__internal_token"; then
    __cargo__publish_to_internal "$__cargo__dual_pub__version"
  else
    warn "${__cargo__dual_pub__internal_token_var} is not set — skipping the ${__CARGO_PUBLISH_INTERNAL_REGISTRY} registry"
  fi

  if ! version_meets_confidence "$__cargo__dual_pub__version" "$__CARGO_PUBLISH_CONFIDENCE_GATE"; then
    log "Version $__cargo__dual_pub__version is below ${__CARGO_PUBLISH_CONFIDENCE_GATE} confidence — not publishing to crates.io"
    return 0
  fi

  if [ -z "${CARGO_REGISTRY_TOKEN:-}" ]; then
    warn "CARGO_REGISTRY_TOKEN is not set — skipping crates.io for $__cargo__dual_pub__version"
    return 0
  fi

  log "Version $__cargo__dual_pub__version meets ${__CARGO_PUBLISH_CONFIDENCE_GATE} confidence — also publishing to crates.io"
  __cargo__publish_to_crates_io "$__cargo__dual_pub__version"
}

__cargo__collect_publish_excludes() {
  __cargo__collect_excl__version="$1"
  __cargo__collect_excl__members="$(cargo_workspace_get_publishable_members "$__CARGO_PUBLISH_MANIFEST")"

  __CARGO_PUBLISH_EXCLUDE_ARGS=""
  __CARGO_PUBLISH_PENDING=0

  @foreach __cargo__classify_member "$__cargo__collect_excl__members" "$__cargo__collect_excl__version"
}

__cargo__classify_member() {
  __cargo__classify__element="$1"
  __cargo__classify__version="$2"
  __cargo__classify__pkg="$(@unwrap "$__cargo__classify__element")"

  if @is_true "$(__cargo__is_already_published "$__cargo__classify__pkg" "$__cargo__classify__version" "$__CARGO_PUBLISH_REGISTRY")"; then
    log "  $__cargo__classify__pkg@$__cargo__classify__version already published, excluding"
    __CARGO_PUBLISH_EXCLUDE_ARGS="${__CARGO_PUBLISH_EXCLUDE_ARGS} --exclude ${__cargo__classify__pkg}"
  else
    __CARGO_PUBLISH_PENDING=$(( __CARGO_PUBLISH_PENDING + 1 ))
  fi
}

__cargo__run_workspace_publish() {
  __cargo__run_pub__version="$1"
  __cargo__run_pub__registry_flag=""

  __cargo__collect_publish_excludes "$__cargo__run_pub__version"

  if [ "$__CARGO_PUBLISH_PENDING" -eq 0 ]; then
    log "All workspace members already published at $__cargo__run_pub__version"
    return 0
  fi

  __cargo__run_pub__registry_label="${__CARGO_PUBLISH_REGISTRY:-crates.io}"
  log "Publishing $__CARGO_PUBLISH_PENDING workspace member(s) to ${__cargo__run_pub__registry_label}..."
  if [ -n "$__CARGO_PUBLISH_REGISTRY" ]; then
    __cargo__run_pub__registry_flag="--registry $__CARGO_PUBLISH_REGISTRY"
  fi

  # shellcheck disable=SC2086
  cargo publish --workspace --allow-dirty $__cargo__run_pub__registry_flag ${__CARGO_PUBLISH_NO_VERIFY:-} $__CARGO_PUBLISH_DRY_RUN \
    $__CARGO_PUBLISH_EXCLUDE_ARGS \
    ${__CARGO_PUBLISH_MANIFEST:+--manifest-path "$__CARGO_PUBLISH_MANIFEST"}
}

: <<'FUN'
Idempotency probe: prints the struct boolean for whether `name@version` already
shows up in the registry's search index. Used to build `--exclude` flags for
workspace publish retries after a partial failure. NOT suitable as a
post-publish availability check against crates.io -- its search index lags the
sparse index that `cargo publish` waits on. For idempotency on retries, `cargo
search`'s eventual consistency is fine: by the time a human re-runs the publish
workflow, the search index has caught up.
FUN
__cargo__is_already_published() {
  __cargo__is_pub__name="$1"
  __cargo__is_pub__version="$2"
  __cargo__is_pub__registry="${3:-}"

  if [ -n "$__cargo__is_pub__registry" ]; then
    __cargo__is_pub__search_output="$(cargo search "$__cargo__is_pub__name" --registry "$__cargo__is_pub__registry" 2>/dev/null || true)"
  else
    __cargo__is_pub__search_output="$(cargo search "$__cargo__is_pub__name" 2>/dev/null || true)"
  fi

  printf '%s\n' "$__cargo__is_pub__search_output" \
    | @succeeds grep -q "^${__cargo__is_pub__name}[[:space:]]*=[[:space:]]*\"${__cargo__is_pub__version}\""
}
