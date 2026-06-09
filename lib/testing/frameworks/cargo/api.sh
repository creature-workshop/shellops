#!/bin/sh

:<<'DOC'
Cargo test adapter for the TIA system -- the framework layer that knows how to
run a Rust workspace's tests for a selected set of changed test files.

It satisfies the adapter contract from lib/testing/adapter.sh (cargo_run_selected
<file>... and cargo_run_all) and registers itself under the id "cargo".

Path-to-package mapping
-----------------------
cargo does not select tests by file path -- it selects by package (`-p <name>`),
by target, or by a test-name filter. v1 maps at PACKAGE granularity, which is the
natural cargo unit and survives the common gotcha that a crate's directory name
need not equal its package name (e.g. engine/cache -> "opcache",
engine/opgen -> "op_gen").

For each selected file we walk up from the file's directory to the nearest
ancestor Cargo.toml that declares a `[package]` name and take that name; the
walk stops at $PROJ so it never escapes the repo. The owning package names are
de-duplicated and sorted, then run in a single invocation:

  cargo test -p <pkg1> -p <pkg2> ...

Files that map to no package (e.g. a workspace-root file, or a path outside any
crate) contribute nothing; when NONE of the files map to a package we fall back
to a full `cargo test` rather than selecting nothing.
DOC

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/cargo/api.sh" \
  "$SHELLOPS_DIR/lib/testing/adapter.sh"

:<<'DOC'
Runs cargo tests for the packages owning a selected set of test files.

  $@  test file paths, relative to $PROJ

Maps the files to their owning cargo packages (see the module header) and runs
them in one `cargo test -p ...` invocation. With no resolvable package, runs the
whole suite via `cargo test`. The cargo exit code is the function's exit code.

Usage: cargo_run_selected file...
DOC
cargo_run_selected() {
  __cargo_run_selected__packages="$(__cargo__packages_for_files "$@")"

  if [ "$__cargo_run_selected__packages" = "[]" ]; then
    cargo test
    return
  fi

  __cargo_run_selected__count="$(@len "$__cargo_run_selected__packages")"
  __cargo_run_selected__i=0
  set --
  while [ "$__cargo_run_selected__i" -lt "$__cargo_run_selected__count" ]; do
    __cargo_run_selected__pkg="$(@get "$__cargo_run_selected__packages" ".[$__cargo_run_selected__i]")"
    set -- "$@" -p "$__cargo_run_selected__pkg"
    __cargo_run_selected__i=$((__cargo_run_selected__i + 1))
  done

  cargo test "$@"
}

:<<'DOC'
Runs the whole workspace's tests. The cargo exit code is passed through.

Usage: cargo_run_all
DOC
cargo_run_all() {
  cargo test --workspace
}

:<<'DOC'
Returns the sorted, unique set of cargo package names owning the given files, as
a struct string array. Files with no owning package are skipped.

  $@  test file paths, relative to $PROJ
DOC
__cargo__packages_for_files() {
  __cargo__packages_for_files__acc="$(@arr)"

  for __cargo__packages_for_files__file in "$@"; do
    __cargo__packages_for_files__name="$(cargo_package_for_file "$__cargo__packages_for_files__file")"
    if [ -n "$__cargo__packages_for_files__name" ]; then
      __cargo__packages_for_files__acc="$(@push "$__cargo__packages_for_files__acc" \
        "$(@wrap "$__cargo__packages_for_files__name")")"
    fi
  done

  @unique "$__cargo__packages_for_files__acc"
}

# Register under "cargo" exactly once: re-sourcing this module (the registry is
# append-only) must not register it twice. The contract functions above are
# already defined, so registration validates cleanly.
testing_adapter_registered cargo || testing_register_adapter cargo
