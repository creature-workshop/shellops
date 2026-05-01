#!/usr/bin/env bash

: <<'DOC'
Rust project automation API.

Provides rustup setup helpers plus common Cargo checks used by CI jobs and
repository scripts.
DOC

# ── Toolchain setup ──────────────────────────────────────────────────

function rust_setup() {
  local toolchain="${1:-stable}"
  shift || true

  local components=("$@")

  __rust__ensure_path
  __rust__ensure_rustup "$toolchain" "${components[@]}"

  rustup default "$toolchain"
  rustup show
  log "rust $(rustc --version) ready"
}

function __rust__ensure_path() {
  if [[ -n "${GITHUB_PATH:-}" ]]; then
    echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"
  fi

  export PATH="$HOME/.cargo/bin:$PATH"
}

function rust_source_cargo_env() {
  [[ -f "$HOME/.cargo/env" ]] || return 0
  # shellcheck disable=SC1091
  source "$HOME/.cargo/env"
}

function rust_install_rustup() {
  local version="${1:-}"
  shift || true

  local installer
  installer="$(curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs)"

  if [[ -n "$version" ]]; then
    RUSTUP_VERSION="$version" sh -c "$installer" -- "$@"
  else
    sh -c "$installer" -- "$@"
  fi

  rust_source_cargo_env
  __rust__ensure_path
}

function rust_uninstall_rustup() {
  rust_source_cargo_env

  if command -v rustup >/dev/null 2>&1; then
    rustup self uninstall -y
  fi
}

function __rust__ensure_rustup() {
  local toolchain="$1"
  shift

  if command -v rustup &>/dev/null; then
    __rust__install_toolchain "$toolchain" "$@"
    return
  fi

  __rust__install_rustup_toolchain "$toolchain" "$@"
}

function __rust__install_rustup_toolchain() {
  local toolchain="$1"
  shift

  local args=(-y --default-toolchain "$toolchain" --profile minimal)
  local component

  for component in "$@"; do
    args+=(-c "$component")
  done

  rust_install_rustup "" "${args[@]}"
}

function __rust__install_toolchain() {
  local toolchain="$1"
  shift

  local component

  rustup toolchain install "$toolchain" --profile minimal

  for component in "$@"; do
    rustup component add "$component" --toolchain "$toolchain"
  done
}

# ── Cargo operations ─────────────────────────────────────────────────

function rust_fmt_check() {
  cargo fmt --all -- --check
}

function rust_clippy_workspace() {
  cargo clippy --workspace --all-targets --no-default-features -- -D warnings
}

function rust_test_workspace() {
  cargo test --workspace --no-default-features
}

function rust_coverage_workspace() {
  local threshold="${1:-90}"

  rust_cargo_install_locked cargo-tarpaulin
  cargo tarpaulin --engine llvm --workspace --no-default-features --branch --fail-under "$threshold" --out xml
}

function rust_fuzz_check() {
  local project_dir="${1:?usage: rust_fuzz_check <project-dir> <target>}"
  local target="${2:?usage: rust_fuzz_check <project-dir> <target>}"

  rust_install_cargo_fuzz
  (
    cd "$project_dir" || exit
    cargo +nightly fuzz check "$target"
  )
}

function rust_fuzz_replay() {
  local project_dir="${1:?usage: rust_fuzz_replay <project-dir> <target>}"
  local target="${2:?usage: rust_fuzz_replay <project-dir> <target>}"

  rust_install_cargo_fuzz
  (
    cd "$project_dir" || exit
    cargo +nightly fuzz run "$target" -- -runs=0
  )
}

function rust_fuzz_explore() {
  local project_dir="${1:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  local target="${2:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  local seconds="${3:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"

  rust_fuzz_validate_positive_integer "$seconds" "seconds"
  rust_install_cargo_fuzz
  (
    cd "$project_dir" || exit
    mkdir -p "fuzz/artifacts/$target" "fuzz/corpus/$target"
    cargo +nightly fuzz run "$target" -- -max_total_time="$seconds"
  )
}

function rust_fuzz_explore_minutes() {
  local project_dir="${1:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"
  local target="${2:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"
  local minutes="${3:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"

  rust_fuzz_validate_positive_integer "$minutes" "minutes"
  rust_fuzz_explore "$project_dir" "$target" "$((minutes * 60))"
}

function rust_fuzz_explore_minutes_nonblocking() {
  local project_dir="${1:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  local target="${2:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  local minutes="${3:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"

  rust_fuzz_validate_positive_integer "$minutes" "minutes"
  if ! rust_fuzz_explore_minutes "$project_dir" "$target" "$minutes"; then
    log "Fuzz exploration exited non-zero; continuing so crash submission can collect artifacts."
  fi
}

function rust_fuzz_validate_positive_integer() {
  local value="${1:?usage: rust_fuzz_validate_positive_integer <value> <label>}"
  local label="${2:?usage: rust_fuzz_validate_positive_integer <value> <label>}"

  if [[ ! "$value" =~ ^[0-9]+$ || "$value" -eq 0 ]]; then
    error "Fuzz $label must be a positive integer: $value"
    exit 1
  fi
}

function rust_install_cargo_fuzz() {
  rust_cargo_install_locked cargo-fuzz
}

function rust_audit() {
  rust_cargo_install_locked cargo-audit
  cargo audit
}

function rust_cargo_install_locked() {
  local crate="${1:?usage: rust_cargo_install_locked <crate>}"
  local cargo_home="${CARGO_HOME:-$HOME/.cargo}"

  if command -v "$crate" >/dev/null 2>&1; then
    return 0
  fi

  if [[ -x "$cargo_home/bin/$crate" ]]; then
    return 0
  fi

  cargo install "$crate" --locked
}

: <<'DOC'
Returns the platform-appropriate shared library filename for a given name.

  rust_shared_lib_filename godot
  # => libgodot.so  (Linux)
  # => libgodot.dylib (macOS)
DOC
function rust_shared_lib_filename() {
  local name="$1"
  case "$(uname -s)" in
    Darwin) echo "lib${name}.dylib" ;;
    *)      echo "lib${name}.so" ;;
  esac
}

# ── Workspace introspection (via cargo metadata) ─────────────────────

: <<'DOC'
Returns the full cargo metadata JSON (no deps). Accepts an explicit
manifest path, or auto-detects from $PROJ by searching at, above, and
below the project root.

  json="$(rust_metadata)"
  json="$(rust_metadata "./backend/Cargo.toml")"
DOC
function rust_metadata() {
  local manifest_path="${1:-$(__rust__find_nearest_manifest)}"
  cargo metadata --format-version 1 --no-deps --manifest-path "$manifest_path" 2>/dev/null
}

function __rust__find_nearest_manifest() {
  if [[ -f "$PROJ/Cargo.toml" ]]; then
    echo "$PROJ/Cargo.toml"
    return
  fi

  local dir="$PROJ"
  while [[ "$dir" != "/" ]]; do
    dir="$(dirname "$dir")"
    if [[ -f "$dir/Cargo.toml" ]]; then
      echo "$dir/Cargo.toml"
      return
    fi
  done

  local found
  found="$(find "$PROJ" -maxdepth 3 -name Cargo.toml -not -path "*/target/*" -print -quit 2>/dev/null)"

  if [[ -n "$found" ]]; then
    echo "$found"
    return
  fi

  error "no Cargo.toml found at or above $PROJ"
  return 1
}

: <<'DOC'
Returns the workspace root directory.

  rust_workspace_root
  rust_workspace_root "./backend/Cargo.toml"
DOC
function rust_workspace_root() {
  local manifest_path="${1:-}"
  local metadata
  metadata="$(rust_metadata "$manifest_path")"
  jq_get "$metadata" '.workspace_root'
}

: <<'DOC'
Returns the absolute path to the workspace root Cargo.toml.

  rust_workspace_toml
  rust_workspace_toml "./backend/Cargo.toml"
DOC
function rust_workspace_toml() {
  echo "$(rust_workspace_root "$1")/Cargo.toml"
}

: <<'DOC'
Finds the absolute path to a crate's directory by package name.

  rust_find_crate "blizz"
  rust_find_crate "blizz" "./backend/Cargo.toml"
DOC
function rust_find_crate() {
  local name="$1" manifest_path="${2:-}"
  local metadata packages pkg

  metadata="$(rust_metadata "$manifest_path")"
  packages="$(jq_get "$metadata" '.packages')"
  pkg="$(jq_find __rust__match_crate_name "$packages" "$name")"

  if [[ "$pkg" == "null" ]]; then
    error "crate '$name' not found in workspace"
    return 1
  fi

  dirname "$(jq_get "$pkg" '.manifest_path')"
}

function __rust__match_crate_name() {
  local element="$1" target="$2"
  [[ "$(jq_get "$element" '.name')" == "$target" ]]
}

: <<'DOC'
Gets the version of a crate by package name. If no name is given,
returns the version of the first package in the workspace.

  rust_get_crate_version "blizz"
  rust_get_crate_version "blizz" "./backend/Cargo.toml"
DOC
function rust_get_crate_version() {
  local name="${1:-}" manifest_path="${2:-}"
  local metadata packages pkg

  metadata="$(rust_metadata "$manifest_path")"
  packages="$(jq_get "$metadata" '.packages')"

  if [[ -z "$name" ]]; then
    jq_get "$metadata" '.packages[0].version'
    return
  fi

  pkg="$(jq_find __rust__match_crate_name "$packages" "$name")"

  if [[ "$pkg" == "null" ]]; then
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

  rust_set_cargo_version "mypackage" "1.2.3"
  rust_set_cargo_version "mypackage" "1.2.3" "./backend/Cargo.toml"
DOC
function rust_set_cargo_version() {
  local package_name="$1" version="$2" manifest_path="${3:-}"

  local crate_dir
  crate_dir="$(rust_find_crate "$package_name" "$manifest_path")"
  local cargo_toml="${crate_dir}/Cargo.toml"

  local target_toml="$cargo_toml"
  if __rust__uses_workspace_version "$cargo_toml"; then
    target_toml="$(rust_workspace_toml "$manifest_path")"
  fi

  local old_version
  old_version="$(rust_get_crate_version "$package_name" "$manifest_path")"

  if [[ "$old_version" == "$version" ]]; then
    log "already at version '$version'"
    return 0
  fi

  sed -i "s/version = \"${old_version}\"/version = \"${version}\"/" "$target_toml"
  cargo update --manifest-path "$cargo_toml" --package "$package_name" --precise "$version"
  log "Updated ${target_toml} to '$version'"
}

: <<'DOC'
Sets the workspace-level version directly (in [workspace.package]).

  rust_set_workspace_version "1.2.3"
  rust_set_workspace_version "1.2.3" "./backend/Cargo.toml"
DOC
function rust_set_workspace_version() {
  local version="$1" manifest_path="${2:-}"
  local workspace_toml
  workspace_toml="$(rust_workspace_toml "$manifest_path")"

  local old_version
  old_version="$(__rust__read_workspace_package_version "$workspace_toml")"

  if [[ "$old_version" == "$version" ]]; then
    log "workspace already at version '$version'"
    return 0
  fi

  sed -i "s/version = \"${old_version}\"/version = \"${version}\"/" "$workspace_toml"
  log "Updated workspace version in ${workspace_toml} to '$version'"
}

function __rust__uses_workspace_version() {
  local cargo_toml="$1"
  grep -q 'version\.workspace\s*=\s*true' "$cargo_toml" 2>/dev/null
}

function __rust__read_workspace_package_version() {
  local cargo_toml="$1"
  local in_section=false

  while IFS= read -r line; do
    if [[ "$line" == "[workspace.package]" ]]; then
      in_section=true
    elif [[ "$line" == "["* ]]; then
      in_section=false
    elif $in_section && [[ "$line" == version* ]]; then
      local ver="${line#*\"}"
      echo "${ver%\"*}"
      return
    fi
  done < "$cargo_toml"

  echo "0.0.0"
}

