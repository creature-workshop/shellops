#!/bin/sh

import "$SHELLOPS_DIR/lib/cargo/api.sh"
import "$SHELLOPS_DIR/lib/self/api.sh"

: <<'DOC'
Rust project automation API.

Provides rustup setup helpers plus common Cargo checks used by CI jobs and
repository scripts. Cargo tooling (tarpaulin, cargo-fuzz, cargo-audit) is
pinned in ops.lock and provisioned by `ops install`; this API only asserts
that it is present.
DOC

: <<'DOC'
Prints the directory cargo keeps its binaries and registry in. A CARGO_HOME the
caller set wins; otherwise it is the shellops tool home for cargo, so a CI job
that points SHELLOPS_TOOLS_HOME at a cached directory keeps the toolchain in
the cache, and a developer shell keeps ~/.cargo.

    rust_cargo_home                                        ->  /home/me/.cargo
    SHELLOPS_TOOLS_HOME=/p/.opcache/tools rust_cargo_home  ->  /p/.opcache/tools/cargo
DOC
rust_cargo_home() {
  echo "${CARGO_HOME:-$(self_tool_home .cargo)}"
}

: <<'DOC'
Prints the directory rustup keeps its toolchains in, on the same terms as
rust_cargo_home: a RUSTUP_HOME the caller set wins, otherwise the shellops tool
home for rustup.

    rust_rustup_home                                        ->  /home/me/.rustup
    SHELLOPS_TOOLS_HOME=/p/.opcache/tools rust_rustup_home  ->  /p/.opcache/tools/rustup
DOC
rust_rustup_home() {
  echo "${RUSTUP_HOME:-$(self_tool_home .rustup)}"
}

: <<'DOC'
Puts CARGO_HOME and RUSTUP_HOME in the environment of everything this process
runs from here on, at the homes rust_cargo_home and rust_rustup_home name.

rustup, cargo and every crate installed through them read those two variables
to find the toolchain, so a caller that is about to run one of them exports
both first and they all agree on one location.
DOC
__rust__export_rust_homes() {
  CARGO_HOME="$(rust_cargo_home)"
  RUSTUP_HOME="$(rust_rustup_home)"
  export CARGO_HOME RUSTUP_HOME
}

: <<'DOC'
Settles where the Rust toolchain lives before an installer writes it there:
exports both homes for this process, and records them in .opcache/env.sh so
every later job step reads the same two values and finds the toolchain the
cache restored.
DOC
__rust__adopt_rust_homes() {
  __rust__export_rust_homes
  self_add_persistent_env CARGO_HOME "$CARGO_HOME"
  self_add_persistent_env RUSTUP_HOME "$RUSTUP_HOME"
}

__rust__ensure_path() {
  __rust__ensure_path__cargo_bin="$(rust_cargo_home)/bin"

  if [ -n "${GITHUB_PATH:-}" ]; then
    echo "$__rust__ensure_path__cargo_bin" >> "$GITHUB_PATH"
  fi

  self_add_persistent_path "$__rust__ensure_path__cargo_bin"
  export PATH="$__rust__ensure_path__cargo_bin:$PATH"
}

: <<'DOC'
Points CARGO_HOME and RUSTUP_HOME at the toolchain, sources the rustup/cargo
env file and prepends cargo's bin dir to PATH.

For an action that needs cargo in a fresh subprocess. `ops install` provisions
cargo and records it to .opcache/env.sh (sourced by .envrc); this is the
in-process equivalent for code paths that run before that activation.

  rust_prepare_cargo
DOC
rust_prepare_cargo() {
  __rust__export_rust_homes
  rust_source_cargo_env
  __rust__ensure_path
}

rust_source_cargo_env() {
  __rust_source_cargo_env__cargo_env="$(rust_cargo_home)/env"
  [ -f "$__rust_source_cargo_env__cargo_env" ] || return 0
  # shellcheck disable=SC1091
  . "$__rust_source_cargo_env__cargo_env"
}

: <<'DOC'
Runs the upstream rustup installer, into the homes __rust__adopt_rust_homes
settles on, and leaves cargo on PATH for this process and for the steps after
it.

  rust_install_rustup "1.28.2" -y --profile minimal

args:
  $1  The rustup version to install, or "" for whatever upstream serves
  $@  The remaining arguments, passed to the installer script
DOC
rust_install_rustup() {
  __rust_install_rustup__version="${1:-}"
  if [ "$#" -gt 0 ]; then
    shift
  fi

  __rust__adopt_rust_homes

  __rust_install_rustup__installer="$(curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs)"

  if [ -n "$__rust_install_rustup__version" ]; then
    RUSTUP_VERSION="$__rust_install_rustup__version" sh -c "$__rust_install_rustup__installer" -- "$@"
  else
    sh -c "$__rust_install_rustup__installer" -- "$@"
  fi

  rust_source_cargo_env
  __rust__ensure_path
}

: <<'DOC'
Hands the rustup installation the two homes it was installed under and asks it
to remove itself, so `ops uninstall rustup` takes out the toolchain this
project provisioned rather than one in the developer's $HOME.
DOC
rust_uninstall_rustup() {
  __rust__export_rust_homes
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

  # Render the components as "-c <name>" installer flags. Component names are
  # single tokens, so the word split below is safe. Plain shell, because this
  # runs while cli/install may still be on the awk structs backend, which
  # answers no jq-expression verb.
  __rust__install_rustup_toolchain__flags=""
  for __rust__install_rustup_toolchain__component in "$@"; do
    __rust__install_rustup_toolchain__flags="$__rust__install_rustup_toolchain__flags -c $__rust__install_rustup_toolchain__component"
  done

  # shellcheck disable=SC2086
  rust_install_rustup "" -y --default-toolchain "$__rust__install_rustup_toolchain__toolchain" --profile minimal $__rust__install_rustup_toolchain__flags
}

: <<'DOC'
Adds a toolchain and its components to an existing rustup, in the homes
__rust__adopt_rust_homes settles on — the warm path, where a cache restored
rustup itself and only the toolchain is missing.

args:
  $1  The toolchain to install (stable, nightly, 1.90.0...)
  $@  The components to add to it
DOC
__rust__install_toolchain() {
  __rust__install_toolchain__toolchain="$1"
  shift

  __rust__adopt_rust_homes
  rustup toolchain install "$__rust__install_toolchain__toolchain" --profile minimal

  @foreach __rust__add_component "$(@arr "$@")" "$__rust__install_toolchain__toolchain"
}

__rust__add_component() {
  rustup component add "$(@unwrap "$1")" --toolchain "$2"
}

rust_fmt_check() {
  cargo fmt --all -- --check
}

rust_clippy_workspace() {
  cargo clippy --workspace --all-targets --no-default-features --locked -- -D warnings
}

rust_test_workspace() {
  cargo test --workspace --no-default-features --locked
}

rust_coverage_workspace() {
  __rust_coverage_workspace__threshold="${1:-90}"

  rust_assert_cargo_tool cargo-tarpaulin || return 1
  cargo tarpaulin --engine llvm --workspace --no-default-features --locked --branch --fail-under "$__rust_coverage_workspace__threshold" --out xml
}

: <<'DOC'
Prints the target tuple the nightly rustc builds for, e.g.
x86_64-unknown-linux-gnu.

Every fuzz command passes it as --target. cargo-fuzz otherwise takes that
default from its own compile triple, and the only Linux binary it publishes is
a musl one, which cannot carry the sanitizer cargo-fuzz always injects.
DOC
rust_nightly_host_tuple() {
  rustc +nightly --print host-tuple
}

rust_fuzz_check() {
  __rust_fuzz_check__project_dir="${1:?usage: rust_fuzz_check <project-dir> <target>}"
  __rust_fuzz_check__target="${2:?usage: rust_fuzz_check <project-dir> <target>}"

  rust_assert_cargo_tool cargo-fuzz || return 1
  __rust_fuzz_check__host="$(rust_nightly_host_tuple)"
  (
    cd "$__rust_fuzz_check__project_dir" || exit
    cargo +nightly fuzz check \
      --target "$__rust_fuzz_check__host" \
      "$__rust_fuzz_check__target"
  )
}

rust_fuzz_replay() {
  __rust_fuzz_replay__project_dir="${1:?usage: rust_fuzz_replay <project-dir> <target>}"
  __rust_fuzz_replay__target="${2:?usage: rust_fuzz_replay <project-dir> <target>}"

  rust_assert_cargo_tool cargo-fuzz || return 1
  __rust_fuzz_replay__host="$(rust_nightly_host_tuple)"
  (
    cd "$__rust_fuzz_replay__project_dir" || exit
    cargo +nightly fuzz run \
      --target "$__rust_fuzz_replay__host" \
      "$__rust_fuzz_replay__target" \
      -- \
      -runs=0
  )
}

rust_fuzz_explore() {
  __rust_fuzz_explore__project_dir="${1:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  __rust_fuzz_explore__target="${2:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"
  __rust_fuzz_explore__seconds="${3:?usage: rust_fuzz_explore <project-dir> <target> <seconds>}"

  rust_fuzz_validate_positive_integer "$__rust_fuzz_explore__seconds" "seconds"
  rust_assert_cargo_tool cargo-fuzz || return 1
  __rust_fuzz_explore__host="$(rust_nightly_host_tuple)"
  (
    cd "$__rust_fuzz_explore__project_dir" || exit
    mkdir -p "fuzz/artifacts/$__rust_fuzz_explore__target" "fuzz/corpus/$__rust_fuzz_explore__target"
    cargo +nightly fuzz run \
      --target "$__rust_fuzz_explore__host" \
      "$__rust_fuzz_explore__target" \
      -- \
      -max_total_time="$__rust_fuzz_explore__seconds"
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

rust_audit() {
  rust_assert_cargo_tool cargo-audit || return 1
  cargo audit
}

: <<'DOC'
Asserts that a cargo tool is available. Returns 1 with a hint pointing at the
ops.lock entry that provisions it if it is missing.

Cargo tools are pinned in ops.lock and installed by `ops install`, the same as
every other tool in every other ecosystem. Building them on demand from inside
an action puts an unrelated dependency tree on the critical path of the job
that needs it, and hides the pin from the lockfile that is supposed to own it.

  rust_assert_cargo_tool cargo-tarpaulin
DOC
rust_assert_cargo_tool() {
  __rust_assert_cargo_tool__crate="${1:?usage: rust_assert_cargo_tool <crate>}"

  if command -v "$__rust_assert_cargo_tool__crate" >/dev/null 2>&1; then
    return 0
  fi

  error "$__rust_assert_cargo_tool__crate is not installed"
  hint "Provision it with: shell/ops install $__rust_assert_cargo_tool__crate"
  hint ""
  hint "To pin your own version, add it to your ops.lock:"
  hint ""
  hint '  "cargo-binstall": {'
  hint "    \"$__rust_assert_cargo_tool__crate\": {"
  hint '      "version": "<version>",'
  hint '      "args": "--disable-strategies compile"'
  hint '    }'
  hint '  }'
  return 1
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
