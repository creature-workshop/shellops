#!/bin/sh

import "$SHELLOPS_DIR/lib/cargo/api.sh"

: <<'DOC'
Rust project automation API.

Provides rustup setup helpers plus common Cargo checks used by CI jobs and
repository scripts.
DOC

# ── Toolchain setup ──────────────────────────────────────────────────

rust_setup() {
  __rust_setup__toolchain="${1:-stable}"
  if [ "$#" -gt 0 ]; then
    shift
  fi

  __rust__ensure_path
  __rust__ensure_rustup "$__rust_setup__toolchain" "$@"

  rustup default "$__rust_setup__toolchain"
  rustup show
  log "rust $(rustc --version) ready"
}

__rust__ensure_path() {
  __rust__ensure_path__cargo_bin="${CARGO_HOME:-$HOME/.cargo}/bin"

  if [ -n "${GITHUB_PATH:-}" ]; then
    echo "$__rust__ensure_path__cargo_bin" >> "$GITHUB_PATH"
  fi

  export PATH="$__rust__ensure_path__cargo_bin:$PATH"
}

: <<'DOC'
Sources the rustup/cargo env file and prepends cargo's bin dir to PATH.

Call after `rust setup` in a subprocess when a follow-on action needs cargo.
`rust setup` only persists PATH via GITHUB_PATH; this re-exports it in the
current shell and in any action that sources this helper at startup.

  rust_prepare_cargo
DOC
rust_prepare_cargo() {
  rust_source_cargo_env
  __rust__ensure_path
}

rust_source_cargo_env() {
  __rust_source_cargo_env__cargo_env="${CARGO_HOME:-$HOME/.cargo}/env"
  [ -f "$__rust_source_cargo_env__cargo_env" ] || return 0
  # shellcheck disable=SC1091
  . "$__rust_source_cargo_env__cargo_env"
}

rust_install_rustup() {
  __rust_install_rustup__version="${1:-}"
  if [ "$#" -gt 0 ]; then
    shift
  fi

  __rust_install_rustup__installer="$(curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs)"

  if [ -n "$__rust_install_rustup__version" ]; then
    RUSTUP_VERSION="$__rust_install_rustup__version" sh -c "$__rust_install_rustup__installer" -- "$@"
  else
    sh -c "$__rust_install_rustup__installer" -- "$@"
  fi

  rust_source_cargo_env
  __rust__ensure_path
}

rust_uninstall_rustup() {
  rust_source_cargo_env

  if command -v rustup >/dev/null 2>&1; then
    rustup self uninstall -y
  fi
}

__rust__ensure_rustup() {
  __rust__ensure_rustup__toolchain="$1"
  shift

  if command -v rustup >/dev/null 2>&1; then
    __rust__install_toolchain "$__rust__ensure_rustup__toolchain" "$@"
    return
  fi

  __rust__install_rustup_toolchain "$__rust__ensure_rustup__toolchain" "$@"
}

__rust__install_rustup_toolchain() {
  __rust__install_rustup_toolchain__toolchain="$1"
  shift

  # Render the components as "-c <name>" installer flags via a templated
  # @join. Component names are single tokens, so the word split is safe.
  __rust__install_rustup_toolchain__flags="$(@join "$(@arr "$@")" " " '"-c \(.)"')"

  # shellcheck disable=SC2086
  rust_install_rustup "" -y --default-toolchain "$__rust__install_rustup_toolchain__toolchain" --profile minimal $__rust__install_rustup_toolchain__flags
}

__rust__install_toolchain() {
  __rust__install_toolchain__toolchain="$1"
  shift

  rustup toolchain install "$__rust__install_toolchain__toolchain" --profile minimal

  @foreach __rust__add_component "$(@arr "$@")" "$__rust__install_toolchain__toolchain"
}

__rust__add_component() {
  rustup component add "$(@unwrap "$1")" --toolchain "$2"
}

# ── Cargo operations ─────────────────────────────────────────────────

rust_fmt_check() {
  cargo fmt --all -- --check
}

rust_clippy_workspace() {
  cargo clippy --workspace --all-targets --no-default-features -- -D warnings
}

rust_test_workspace() {
  cargo test --workspace --no-default-features
}

rust_coverage_workspace() {
  __rust_coverage_workspace__threshold="${1:-90}"
  __rust_coverage_workspace__tarpaulin_version="${RUST_TARPAULIN_VERSION:-0.35.4}"

  rust_cargo_install_locked cargo-tarpaulin "$__rust_coverage_workspace__tarpaulin_version"
  cargo tarpaulin --engine llvm --workspace --no-default-features --branch --fail-under "$__rust_coverage_workspace__threshold" --out xml
}

rust_fuzz_check() {
  __rust_fuzz_check__project_dir="${1:?usage: rust_fuzz_check <project-dir> <target>}"
  __rust_fuzz_check__target="${2:?usage: rust_fuzz_check <project-dir> <target>}"

  rust_install_cargo_fuzz
  (
    cd "$__rust_fuzz_check__project_dir" || exit
    cargo +nightly fuzz check "$__rust_fuzz_check__target"
  )
}

rust_fuzz_replay() {
  __rust_fuzz_replay__project_dir="${1:?usage: rust_fuzz_replay <project-dir> <target>}"
  __rust_fuzz_replay__target="${2:?usage: rust_fuzz_replay <project-dir> <target>}"

  rust_install_cargo_fuzz
  (
    cd "$__rust_fuzz_replay__project_dir" || exit
    cargo +nightly fuzz run "$__rust_fuzz_replay__target" -- -runs=0
  )
}

rust_fuzz_explore() {
  __rust_fuzz_explore__project_dir="${1:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  __rust_fuzz_explore__target="${2:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  __rust_fuzz_explore__seconds="${3:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"

  rust_fuzz_validate_positive_integer "$__rust_fuzz_explore__seconds" "seconds"
  rust_install_cargo_fuzz
  (
    cd "$__rust_fuzz_explore__project_dir" || exit
    mkdir -p "fuzz/artifacts/$__rust_fuzz_explore__target" "fuzz/corpus/$__rust_fuzz_explore__target"
    cargo +nightly fuzz run "$__rust_fuzz_explore__target" -- -max_total_time="$__rust_fuzz_explore__seconds"
  )
}

rust_fuzz_explore_minutes() {
  __rust_fuzz_explore_minutes__project_dir="${1:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"
  __rust_fuzz_explore_minutes__target="${2:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"
  __rust_fuzz_explore_minutes__minutes="${3:?usage: rust_fuzz_explore_minutes <project-dir> <target> <minutes>}"

  rust_fuzz_validate_positive_integer "$__rust_fuzz_explore_minutes__minutes" "minutes"
  rust_fuzz_explore "$__rust_fuzz_explore_minutes__project_dir" "$__rust_fuzz_explore_minutes__target" "$((__rust_fuzz_explore_minutes__minutes * 60))"
}

rust_fuzz_explore_minutes_nonblocking() {
  __rust_fuzz_explore_minutes_nonblocking__project_dir="${1:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  __rust_fuzz_explore_minutes_nonblocking__target="${2:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"
  __rust_fuzz_explore_minutes_nonblocking__minutes="${3:?usage: rust_fuzz_explore_minutes_nonblocking <project-dir> <target> <minutes>}"

  rust_fuzz_validate_positive_integer "$__rust_fuzz_explore_minutes_nonblocking__minutes" "minutes"
  if ! rust_fuzz_explore_minutes "$__rust_fuzz_explore_minutes_nonblocking__project_dir" "$__rust_fuzz_explore_minutes_nonblocking__target" "$__rust_fuzz_explore_minutes_nonblocking__minutes"; then
    log "Fuzz exploration exited non-zero; continuing so crash submission can collect artifacts."
  fi
}

rust_fuzz_validate_positive_integer() {
  __rust_fuzz_validate_positive_integer__value="${1:?usage: rust_fuzz_validate_positive_integer <value> <label>}"
  __rust_fuzz_validate_positive_integer__label="${2:?usage: rust_fuzz_validate_positive_integer <value> <label>}"

  case "$__rust_fuzz_validate_positive_integer__value" in
    *[!0-9]*|'')
      error "Fuzz $__rust_fuzz_validate_positive_integer__label must be a positive integer: $__rust_fuzz_validate_positive_integer__value"
      exit 1
      ;;
  esac

  if [ "$__rust_fuzz_validate_positive_integer__value" -eq 0 ]; then
    error "Fuzz $__rust_fuzz_validate_positive_integer__label must be a positive integer: $__rust_fuzz_validate_positive_integer__value"
    exit 1
  fi
}

rust_install_cargo_fuzz() {
  if rust_cargo_tool_installed cargo-fuzz; then
    return 0
  fi

  # Install unlocked, unlike our other cargo tools. cargo-fuzz's published
  # Cargo.lock pins rustix 0.36.5, which no longer compiles on current nightly:
  # it gates internal `rustc_*` attributes behind a `rustc_attrs` cfg probe that
  # newer rustc rejects ("attributes starting with `rustc` are reserved"). The
  # cargo-fuzz manifest itself already allows a current rustix; only the bundled
  # lockfile held it back. Resolving fresh (no --locked) picks an up-to-date
  # rustix that builds cleanly. Pinning an older nightly to match the stale lock
  # isn't an option -- the fuzz jobs intentionally track nightly.
  #
  # Release-profile LTO has segfaulted building cargo tools on CI runners.
  CARGO_PROFILE_RELEASE_LTO=false cargo install cargo-fuzz
}

rust_audit() {
  rust_cargo_install_locked cargo-audit
  cargo audit
}

rust_cargo_install_locked() {
  __rust_cargo_install_locked__crate="${1:?usage: rust_cargo_install_locked <crate> [version]}"
  __rust_cargo_install_locked__version="${2:-}"

  if rust_cargo_tool_installed "$__rust_cargo_install_locked__crate" "$__rust_cargo_install_locked__version"; then
    return 0
  fi

  set -- install "$__rust_cargo_install_locked__crate" --locked
  if [ -n "$__rust_cargo_install_locked__version" ]; then
    set -- "$@" --version "$__rust_cargo_install_locked__version"
  fi

  # Release-profile LTO has segfaulted while building coverage tools on CI runners.
  CARGO_PROFILE_RELEASE_LTO=false cargo "$@"
}

rust_cargo_tool_installed() {
  __rust_cargo_tool_installed__crate="${1:?usage: rust_cargo_tool_installed <crate> [version]}"
  __rust_cargo_tool_installed__version="${2:-}"
  __rust_cargo_tool_installed__bin="${CARGO_HOME:-$HOME/.cargo}/bin/$__rust_cargo_tool_installed__crate"

  if [ -x "$__rust_cargo_tool_installed__bin" ]; then
    __rust__cargo_tool_matches_version "$__rust_cargo_tool_installed__bin" "$__rust_cargo_tool_installed__version"
    return
  fi

  if command -v "$__rust_cargo_tool_installed__crate" >/dev/null 2>&1; then
    __rust__cargo_tool_matches_version "$__rust_cargo_tool_installed__crate" "$__rust_cargo_tool_installed__version"
    return
  fi

  return 1
}

__rust__cargo_tool_matches_version() {
  if [ -z "${2:-}" ]; then
    return 0
  fi

  "$1" --version 2>/dev/null | grep -q "$2"
}

: <<'DOC'
Returns the platform-appropriate shared library filename for a given name.

  rust_shared_lib_filename godot
  # => libgodot.so  (Linux)
  # => libgodot.dylib (macOS)
DOC
rust_shared_lib_filename() {
  case "$(uname -s)" in
    Darwin) echo "lib${1}.dylib" ;;
    *)      echo "lib${1}.so" ;;
  esac
}
