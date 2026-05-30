#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/toml/api.sh" \
  "$SHELLOPS_DIR/lib/versions.api.sh"

: <<'DOC'
Cargo workspace and manifest management.

Provides introspection (metadata, crate lookup, version reading),
version management (set/sync versions), dependency helpers, and
workspace-aware publishing with topological ordering.
DOC

# ── Workspace introspection (via cargo metadata) ─────────────────────

: <<'DOC'
Returns the full cargo metadata JSON (no deps). Accepts an explicit
manifest path, or auto-detects from $PROJ by searching at, above, and
below the project root.

  json="$(cargo_metadata)"
  json="$(cargo_metadata "./backend/Cargo.toml")"
DOC
function __cargo__resolve_manifest_path() {
  if [[ $# -eq 0 || -z "${1-}" ]]; then
    __cargo__find_nearest_manifest
    return $?
  fi

  local manifest_path="$1"

  if [[ "$manifest_path" != /* ]]; then
    local base="${PROJ:-${PWD:-.}}"
    manifest_path="$base/$manifest_path"
  fi

  if [[ ! -f "$manifest_path" ]]; then
    error "Cargo manifest not found: $manifest_path"
    return 1
  fi

  echo "$manifest_path"
}

function cargo_metadata() {
  local manifest_path output

  manifest_path="$(__cargo__resolve_manifest_path "$@")" || return 1

  if ! command -v cargo >/dev/null 2>&1; then
    error "cargo not found on PATH; run 'action rust setup' (or rust_prepare_cargo) first"
    return 1
  fi

  if ! output="$(
    cargo metadata --format-version 1 --no-deps --manifest-path "$manifest_path" 2>&1
  )"; then
    error "cargo metadata failed for ${manifest_path}: ${output##*$'\n'}"
    return 1
  fi

  echo "$output"
}

function __cargo__find_nearest_manifest() {
  local proj="${PROJ:-${PWD:-.}}"

  if [[ -f "$proj/Cargo.toml" ]]; then
    echo "$proj/Cargo.toml"
    return
  fi

  local dir="$proj"
  while [[ "$dir" != "/" ]]; do
    dir="$(dirname "$dir")"
    if [[ -f "$dir/Cargo.toml" ]]; then
      echo "$dir/Cargo.toml"
      return
    fi
  done

  local found
  found="$(find "$proj" -maxdepth 3 -name Cargo.toml -not -path "*/target/*" -print -quit 2>/dev/null)"

  if [[ -n "$found" ]]; then
    echo "$found"
    return
  fi

  error "no Cargo.toml found at or above $proj"
  return 1
}

: <<'DOC'
Returns the workspace root directory.

  cargo_workspace_root
  cargo_workspace_root "./backend/Cargo.toml"
DOC
function cargo_workspace_root() {
  local metadata root
  metadata="$(cargo_metadata "$@")" || return 1
  root="$(jq_get "$metadata" '.workspace_root')"

  if [[ -z "$root" || "$root" == "null" ]]; then
    error "cargo metadata did not return workspace_root"
    return 1
  fi

  echo "$root"
}

: <<'DOC'
Returns the absolute path to the workspace root Cargo.toml.

  cargo_workspace_toml
  cargo_workspace_toml "./backend/Cargo.toml"
DOC
function cargo_workspace_toml() {
  echo "$(cargo_workspace_root "$1")/Cargo.toml"
}

: <<'DOC'
Finds the absolute path to a crate's directory by package name.

  cargo_find_crate "blizz"
  cargo_find_crate "blizz" "./backend/Cargo.toml"
DOC
function cargo_find_crate() {
  local name="$1" manifest_path="${2:-}"
  local metadata packages pkg

  metadata="$(cargo_metadata "$manifest_path")"
  packages="$(jq_get "$metadata" '.packages')"
  pkg="$(jq_find __cargo__match_crate_name "$packages" "$name")"

  if ! jq_defined "$pkg"; then
    error "crate '$name' not found in workspace"
    return 1
  fi

  dirname "$(jq_get "$pkg" '.manifest_path')"
}

function __cargo__match_crate_name() {
  local element="$1" target="$2"
  [[ "$(jq_get "$element" '.name')" == "$target" ]]
}

: <<'DOC'
Gets the version of a crate by package name. If no name is given,
returns the version of the first package in the workspace.

  cargo_get_crate_version "blizz"
  cargo_get_crate_version "blizz" "./backend/Cargo.toml"
DOC
function cargo_get_crate_version() {
  local name="${1:-}" manifest_path="${2:-}"
  local metadata packages pkg

  metadata="$(cargo_metadata "$manifest_path")"
  packages="$(jq_get "$metadata" '.packages')"

  if [[ -z "$name" ]]; then
    jq_get "$metadata" '.packages[0].version'
    return
  fi

  pkg="$(jq_find __cargo__match_crate_name "$packages" "$name")"

  if ! jq_defined "$pkg"; then
    error "crate '$name' not found in workspace"
    return 1
  fi

  jq_get "$pkg" '.version'
}

# ── Version management ────────────────────────────────────────────────

: <<'DOC'
Sets the version for a specific crate and updates the lockfile. Detects
whether the crate uses workspace-inherited versioning and updates the
correct Cargo.toml accordingly.

  cargo_set_crate_version "mypackage" "1.2.3"
  cargo_set_crate_version "mypackage" "1.2.3" "./backend/Cargo.toml"
DOC
function cargo_set_crate_version() {
  local package_name="$1" version="$2" manifest_path="${3:-}"

  local crate_dir
  crate_dir="$(cargo_find_crate "$package_name" "$manifest_path")"
  local cargo_toml="${crate_dir}/Cargo.toml"

  if __cargo__uses_workspace_version "$cargo_toml"; then
    cargo_set_workspace_version "$version" "$manifest_path"
    return
  fi

  local old_version
  old_version="$(cargo_get_crate_version "$package_name" "$manifest_path")"

  if [[ "$old_version" == "$version" ]]; then
    log "already at version '$version'"
    return 0
  fi

  toml_replace "$cargo_toml" "package" "version" "$old_version" "$version"
  __cargo__update_lockfile "$cargo_toml" "$package_name" "$version"
  log "Updated ${cargo_toml} to '$version'"
}

function __cargo__update_lockfile() {
  local manifest="$1" package="$2" version="$3"
  cargo update --manifest-path "$manifest" --package "$package" --precise "$version"
}

: <<'DOC'
Sets the workspace-level version directly (in [workspace.package]).

  cargo_set_workspace_version "1.2.3"
  cargo_set_workspace_version "1.2.3" "./backend/Cargo.toml"
DOC
function cargo_set_workspace_version() {
  local version="$1" manifest_path="${2:-}"
  local workspace_toml
  workspace_toml="$(cargo_workspace_toml "$manifest_path")"

  local old_version
  old_version="$(__cargo__read_workspace_package_version "$workspace_toml")"

  if [[ "$old_version" == "$version" ]]; then
    log "workspace already at version '$version'"
    return 0
  fi

  toml_replace "$workspace_toml" "workspace.package" "version" "$old_version" "$version"
  log "Updated workspace version in ${workspace_toml} to '$version'"

  cargo_workspace_sync_versions "$version" "$manifest_path"
}

function __cargo__uses_workspace_version() {
  local cargo_toml="$1"
  grep -q 'version\.workspace\s*=\s*true' "$cargo_toml" 2>/dev/null
}

function __cargo__read_workspace_package_version() {
  local version
  version="$(toml_get "$1" "workspace.package" "version")"
  echo "${version:-0.0.0}"
}

# ── Dependency helpers ────────────────────────────────────────────────

: <<'DOC'
Returns 0 if dep_name appears as a key under any [*dependencies*] section.

  cargo_has_dep "Cargo.toml" "serde"
DOC
function cargo_has_dep() {
  local file="$1" dep_name="$2"
  local in_deps=false

  while IFS= read -r line; do
    if [[ "$line" =~ ^\[.*dependencies.*\] ]]; then
      in_deps=true
    elif [[ "$line" == "["* ]]; then
      in_deps=false
    elif $in_deps && [[ "$line" =~ ^[[:space:]]*\"?${dep_name}\"?[[:space:]]*= ]]; then
      return 0
    fi
  done < "$file"

  return 1
}

: <<'DOC'
For an inline table dep with path = ..., ensures version = "=<ver>" is
present and correct. Scopes to any [*dependencies*] section.

  cargo_set_dep_version "Cargo.toml" "blizz-derive" "2.0.1"
DOC
function cargo_set_dep_version() {
  local file="$1" dep_name="$2" version="$3"
  __cargo__set_dep_version_in_section "$file" "$dep_name" "$version" "dependencies"
}

: <<'DOC'
Same as cargo_set_dep_version but scoped to [workspace.dependencies] only.

  cargo_set_workspace_dep_version "Cargo.toml" "blizz-derive" "2.0.1"
DOC
function cargo_set_workspace_dep_version() {
  local file="$1" dep_name="$2" version="$3"
  __cargo__set_dep_version_in_section "$file" "$dep_name" "$version" "workspace.dependencies"
}

function __cargo__set_dep_version_in_section() {
  local file="$1" dep_name="$2" version="$3" section_pattern="$4"
  local temp_file="${file}.tmp"
  local in_section=false

  while IFS= read -r line; do
    if [[ "$section_pattern" == "workspace.dependencies" ]]; then
      if [[ "$line" == "[workspace.dependencies]" ]]; then
        in_section=true
      elif [[ "$line" == "["* ]]; then
        in_section=false
      fi
    else
      if [[ "$line" =~ ^\[.*dependencies.*\] ]]; then
        in_section=true
      elif [[ "$line" == "["* ]]; then
        in_section=false
      fi
    fi

    if $in_section && [[ "$line" =~ ^[[:space:]]*\"?${dep_name}\"?[[:space:]]*= ]] && [[ "$line" == *"path"* ]]; then
      line="$(toml_inline_set "$line" "version" "\"=${version}\"")"
    fi

    echo "$line"
  done < "$file" > "$temp_file"
  mv "$temp_file" "$file"
}

function __cargo__set_dep_registry_in_section() {
  local file="$1" dep_name="$2" registry="$3"
  local temp_file="${file}.tmp"
  local in_section=false

  while IFS= read -r line; do
    if [[ "$line" =~ ^\[.*dependencies.*\] ]]; then
      in_section=true
    elif [[ "$line" == "["* ]]; then
      in_section=false
    fi

    if $in_section && [[ "$line" =~ ^[[:space:]]*\"?${dep_name}\"?[[:space:]]*= ]] && [[ "$line" == *"path"* ]]; then
      line="$(toml_inline_set "$line" "registry" "\"${registry}\"")"
    fi

    echo "$line"
  done < "$file" > "$temp_file"
  mv "$temp_file" "$file"
}

: <<'DOC'
Injects registry = "<name>" into all internal path dep specs across a workspace.
Operates on the files in-place — intended for use on a disposable temp copy.

  cargo_workspace_inject_dep_registry "internal" "./Cargo.toml"
DOC
function cargo_workspace_inject_dep_registry() {
  local registry="$1" manifest_path="${2:-}"
  local internal_deps

  internal_deps="$(cargo_workspace_get_internal_deps "$manifest_path")"

  local count
  count="$(jq_len "$internal_deps")"

  for ((i = 0; i < count; i++)); do
    local consumer dep
    consumer="$(jq_get "$internal_deps" ".[$i].consumer")"
    dep="$(jq_get "$internal_deps" ".[$i].dep")"
    __cargo__set_dep_registry_in_section "$consumer" "$dep" "$registry"
  done

  log "Injected registry = \"${registry}\" into internal dep specs"
}

# ── Workspace publishing ──────────────────────────────────────────────

: <<'DOC'
Returns a JSON array of internal path dependencies in the workspace.
Each entry is: { "consumer": "<manifest_path>", "dep": "<package_name>" }

Only includes deps where both consumer and dep are workspace members.

  cargo_workspace_get_internal_deps
  cargo_workspace_get_internal_deps "./backend/Cargo.toml"
DOC
function cargo_workspace_get_internal_deps() {
  local manifest_path="${1:-}"
  local metadata

  metadata="$(cargo_metadata "$manifest_path")"
  jq_run "$SHELLOPS_DIR/lib/cargo/get_internal_deps.jq" "$metadata"
}

: <<'DOC'
Ensures every internal path dep has version = "=<version>".
Handles both [workspace.dependencies] entries and inline path deps.

  cargo_workspace_sync_versions "1.2.3"
  cargo_workspace_sync_versions "1.2.3" "./backend/Cargo.toml"
DOC
function cargo_workspace_sync_versions() {
  local version="$1" manifest_path="${2:-}"
  local internal_deps workspace_toml

  internal_deps="$(cargo_workspace_get_internal_deps "$manifest_path")"
  workspace_toml="$(cargo_workspace_toml "$manifest_path")"

  __cargo__sync_workspace_deps_section "$workspace_toml" "$version" "$manifest_path"
  jq_foreach __cargo__sync_one_dep "$internal_deps" "$version"

  log "Internal dep versions synced to '=${version}'"
}

function __cargo__sync_one_dep() {
  local element="$1" version="$2"
  local consumer dep
  consumer="$(jq_get "$element" '.consumer')"
  dep="$(jq_get "$element" '.dep')"
  __cargo__sync_dep_version_in_file "$consumer" "$dep" "$version"
}

function __cargo__sync_workspace_deps_section() {
  local cargo_toml="$1" version="$2" manifest_path="${3:-}"

  [[ ! -f "$cargo_toml" ]] && return

  local internal_deps
  internal_deps="$(cargo_workspace_get_internal_deps "$manifest_path")"
  local count
  count="$(jq_len "$internal_deps")"

  for ((i = 0; i < count; i++)); do
    local dep_name
    dep_name="$(jq_get "$internal_deps" ".[$i].dep")"
    cargo_set_workspace_dep_version "$cargo_toml" "$dep_name" "$version"
  done
}

function __cargo__sync_dep_version_in_file() {
  local cargo_toml="$1" dep_name="$2" version="$3"

  [[ ! -f "$cargo_toml" ]] && return
  cargo_has_dep "$cargo_toml" "$dep_name" || return 0
  cargo_set_dep_version "$cargo_toml" "$dep_name" "$version"
}

: <<'DOC'
Returns the number of publishable workspace members (those without
publish = false or publish = []).

  cargo_workspace_get_publishable_count
  cargo_workspace_get_publishable_count "./backend/Cargo.toml"
DOC
function cargo_workspace_get_publishable_count() {
  local manifest_path="${1:-}"
  local metadata

  metadata="$(cargo_metadata "$manifest_path")"
  jq_run "$SHELLOPS_DIR/lib/cargo/get_publishable_count.jq" "$metadata"
}

: <<'DOC'
Returns a JSON array of publishable workspace member package names.
Excludes members that opt out via `publish = false` or `publish = []`.

Order is whatever cargo metadata returns — `cargo publish --workspace`
resolves topological order itself, so callers should not depend on it.

  cargo_workspace_get_publishable_members
  cargo_workspace_get_publishable_members "./backend/Cargo.toml"
DOC
function cargo_workspace_get_publishable_members() {
  local manifest_path="${1:-}"
  local metadata
  metadata="$(cargo_metadata "$manifest_path")"
  jq_run "$SHELLOPS_DIR/lib/cargo/get_publishable_members.jq" "$metadata"
}

: <<'DOC'
Validates that all internal path deps have the correct version pin.
Returns 0 if valid, 1 if violations found (prints errors to stderr).

  cargo_workspace_validate_versions "1.2.3"
  cargo_workspace_validate_versions "1.2.3" "./backend/Cargo.toml"
DOC
function cargo_workspace_validate_versions() {
  local expected_version="$1" manifest_path="${2:-}"
  local internal_deps

  internal_deps="$(cargo_workspace_get_internal_deps "$manifest_path")"

  __CARGO__VALIDATE_VIOLATIONS=0
  jq_foreach __cargo__validate_one_dep "$internal_deps" "$expected_version"

  if [[ $__CARGO__VALIDATE_VIOLATIONS -gt 0 ]]; then
    hint "run \`shell/action cargo sync-version --workspace ${expected_version}\`"
    unset __CARGO__VALIDATE_VIOLATIONS
    return 1
  fi
  unset __CARGO__VALIDATE_VIOLATIONS
  return 0
}

function __cargo__validate_one_dep() {
  local element="$1" expected_version="$2"
  local consumer dep
  consumer="$(jq_get "$element" '.consumer')"
  dep="$(jq_get "$element" '.dep')"

  local check_file="$consumer"
  if grep -q "${dep}\.workspace\s*=\s*true\|${dep}\s*=.*workspace\s*=\s*true" "$consumer" 2>/dev/null; then
    local ws_root
    ws_root="$(dirname "$consumer")"
    while [[ "$ws_root" != "/" ]]; do
      if grep -q '^\[workspace\]' "${ws_root}/Cargo.toml" 2>/dev/null; then
        check_file="${ws_root}/Cargo.toml"
        break
      fi
      ws_root="$(dirname "$ws_root")"
    done
  fi

  if grep -q "${dep}.*version\s*=\s*\"=${expected_version}\"" "$check_file" 2>/dev/null; then
    return 0
  fi

  local found_version="(missing)"
  local existing
  existing="$(grep -oP "${dep}.*version\s*=\s*\"\K[^\"]*" "$check_file" 2>/dev/null || true)"
  [[ -n "$existing" ]] && found_version="$existing"

  error "internal dep '$dep' in $check_file has stale version spec"
  log "  found:    version = \"${found_version}\""
  log "  expected: version = \"=${expected_version}\""
  __CARGO__VALIDATE_VIOLATIONS=$(( __CARGO__VALIDATE_VIOLATIONS + 1 ))
}

: <<'DOC'
Publishes all workspace members via `cargo publish --workspace` (Cargo 1.90+).
Validates internal dep versions before starting. Already-published members
are passed to cargo as `--exclude` flags so retries after partial failures
remain idempotent.

When --confidence-gate is set, every version is published to
--internal-registry first from a sandbox copy (with --no-verify, since the
verify step would otherwise resolve internal deps from crates.io). Versions
at or above the gate are then also published to crates.io with full
verification. Cargo handles dependency ordering, batching, and index waits.

Without --confidence-gate, publishes go to --registry (or the default).

  cargo_workspace_publish "1.2.3" [--registry <name>] [--dry-run] \
    [--confidence-gate <ch>] [--internal-registry <name>]
DOC
function cargo_workspace_publish() {
  local version="$1"; shift
  __CARGO_PUBLISH_REGISTRY=""
  __CARGO_PUBLISH_DRY_RUN=""
  __CARGO_PUBLISH_MANIFEST=""
  __CARGO_PUBLISH_CONFIDENCE_GATE=""
  __CARGO_PUBLISH_INTERNAL_REGISTRY="internal"
  __CARGO_PUBLISH_NO_VERIFY=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --registry) __CARGO_PUBLISH_REGISTRY="$2"; shift ;;
      --dry-run) __CARGO_PUBLISH_DRY_RUN="--dry-run" ;;
      --cargo-path) __CARGO_PUBLISH_MANIFEST="$2"; shift ;;
      --confidence-gate) __CARGO_PUBLISH_CONFIDENCE_GATE="$2"; shift ;;
      --internal-registry) __CARGO_PUBLISH_INTERNAL_REGISTRY="$2"; shift ;;
    esac
    shift
  done

  if ! cargo_workspace_validate_versions "$version" "$__CARGO_PUBLISH_MANIFEST"; then
    error "Internal dep version validation failed. Aborting publish."
    return 1
  fi

  if [[ -n "$__CARGO_PUBLISH_CONFIDENCE_GATE" && -z "$__CARGO_PUBLISH_REGISTRY" ]]; then
    __cargo__dual_publish "$version"
  else
    __cargo__run_workspace_publish "$version"
  fi

  unset __CARGO_PUBLISH_REGISTRY __CARGO_PUBLISH_DRY_RUN __CARGO_PUBLISH_MANIFEST \
    __CARGO_PUBLISH_CONFIDENCE_GATE __CARGO_PUBLISH_INTERNAL_REGISTRY __CARGO_PUBLISH_NO_VERIFY \
    __CARGO_PUBLISH_EXCLUDE_ARGS __CARGO_PUBLISH_PENDING
}

function __cargo__dual_publish() {
  local version="$1"

  local token_var="CARGO_REGISTRIES_${__CARGO_PUBLISH_INTERNAL_REGISTRY^^}_TOKEN"
  if [[ -z "${!token_var:-}" ]]; then
    warn "${token_var} is not set — cannot publish to ${__CARGO_PUBLISH_INTERNAL_REGISTRY} registry, skipping"
    return 0
  fi

  local workspace_root
  workspace_root="$(cargo_workspace_root "$__CARGO_PUBLISH_MANIFEST")"

  # Publish to internal from a sandboxed temp copy
  local tmpdir
  tmpdir="$(mktemp -d)"
  trap 'rm -rf "$tmpdir"' EXIT

  log "Creating sandbox copy for internal publish..."
  tar -C "$workspace_root" --exclude=target --exclude=.git -cf - . | tar -C "$tmpdir" -xf -

  local tmp_manifest="$tmpdir/Cargo.toml"
  cargo_workspace_inject_dep_registry "$__CARGO_PUBLISH_INTERNAL_REGISTRY" "$tmp_manifest"

  log "Publishing to ${__CARGO_PUBLISH_INTERNAL_REGISTRY} registry..."
  __CARGO_PUBLISH_REGISTRY="$__CARGO_PUBLISH_INTERNAL_REGISTRY"
  __CARGO_PUBLISH_NO_VERIFY="--no-verify"
  local saved_manifest="$__CARGO_PUBLISH_MANIFEST"
  __CARGO_PUBLISH_MANIFEST="$tmp_manifest"
  __cargo__run_workspace_publish "$version"

  rm -rf "$tmpdir"
  trap - EXIT
  __CARGO_PUBLISH_MANIFEST="$saved_manifest"

  # If confidence met, publish to crates.io from the original workspace
  if version_meets_confidence "$version" "$__CARGO_PUBLISH_CONFIDENCE_GATE"; then
    log "Version $version meets ${__CARGO_PUBLISH_CONFIDENCE_GATE} confidence — also publishing to crates.io"
    __CARGO_PUBLISH_REGISTRY="crates-io"
    __CARGO_PUBLISH_NO_VERIFY=""
    __cargo__run_workspace_publish "$version"
  fi
}

function __cargo__collect_publish_excludes() {
  local version="$1"
  local members
  members="$(cargo_workspace_get_publishable_members "$__CARGO_PUBLISH_MANIFEST")"

  __CARGO_PUBLISH_EXCLUDE_ARGS=()
  __CARGO_PUBLISH_PENDING=0

  jq_foreach __cargo__classify_member "$members" "$version"
}

function __cargo__classify_member() {
  local element="$1" version="$2"
  local pkg
  pkg="$(jq_unwrap "$element")"

  if __cargo__is_already_published "$pkg" "$version" "$__CARGO_PUBLISH_REGISTRY"; then
    log "  $pkg@$version already published, excluding"
    __CARGO_PUBLISH_EXCLUDE_ARGS+=(--exclude "$pkg")
  else
    __CARGO_PUBLISH_PENDING=$(( __CARGO_PUBLISH_PENDING + 1 ))
  fi
}

function __cargo__run_workspace_publish() {
  local version="$1"
  local registry_label registry_flag=""

  __cargo__collect_publish_excludes "$version"

  if [[ $__CARGO_PUBLISH_PENDING -eq 0 ]]; then
    log "All workspace members already published at $version"
    return 0
  fi

  registry_label="${__CARGO_PUBLISH_REGISTRY:-crates.io}"
  log "Publishing $__CARGO_PUBLISH_PENDING workspace member(s) to ${registry_label}..."
  [[ -n "$__CARGO_PUBLISH_REGISTRY" ]] && registry_flag="--registry $__CARGO_PUBLISH_REGISTRY"

  # shellcheck disable=SC2086
  cargo publish --workspace --allow-dirty $registry_flag ${__CARGO_PUBLISH_NO_VERIFY:-} $__CARGO_PUBLISH_DRY_RUN \
    "${__CARGO_PUBLISH_EXCLUDE_ARGS[@]}" \
    ${__CARGO_PUBLISH_MANIFEST:+--manifest-path "$__CARGO_PUBLISH_MANIFEST"}
}

# Idempotency probe: returns 0 if `name@version` already shows up in the
# registry's search index. Used to build `--exclude` flags for workspace
# publish retries after a partial failure. NOT suitable as a post-publish
# availability check against crates.io — its search index lags the sparse
# index that `cargo publish` waits on. For idempotency on retries, `cargo
# search`'s eventual consistency is fine: by the time a human re-runs the
# publish workflow, the search index has caught up.
function __cargo__is_already_published() {
  local name="$1" version="$2" registry="${3:-}"

  local search_output
  if [[ -n "$registry" ]]; then
    search_output="$(cargo search "$name" --registry "$registry" 2>/dev/null || true)"
  else
    search_output="$(cargo search "$name" 2>/dev/null || true)"
  fi

  echo "$search_output" | grep -q "^${name}\s*=\s*\"${version}\""
}
