#!/usr/bin/env bash

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

:<<'FRAGMENT'
What a doctest run of a suite leaves behind: the report directory, the JUnit
path the escape join reads, and the translation of libtest's text output into
that report, each doctest keyed by its repo-relative file.
FRAGMENT

__rust_doctest__DIR="$SHELLOPS_DIR/lib/testing/frameworks/rust_doctest"

:<<'FUN'
The absolute directory a run of the suite leaves its report in: target/rust_doctest
under the workspace's target directory (CARGO_TARGET_DIR when set). Holds the
run's own output as run.log and the JUnit translated from it as junit.xml. A
top-level helper shared by the run and the report path.

args:
  $1  The effective suite config
FUN
__rust_doctest__report_dir() {
  printf '%s/rust_doctest' "${CARGO_TARGET_DIR:-$(__cargo__workspace_root "$1")/target}"
}

:<<'FUN'
The absolute path of the JUnit report a run of the suite leaves behind. This is
the path the escape join reads, so the writer and the reader agree on it here.

args:
  $1  The effective suite config
FUN
__rust_doctest__junit_path() {
  printf '%s/junit.xml' "$(__rust_doctest__report_dir "$1")"
}

:<<'FUN'
The crate directories junit.awk needs to spell a doctest's file repo-relative,
as "<crate>=<dir>" pairs separated by spaces, one per tracked package.

  __rust_doctest__package_roots_map  ->  "errors=engine/errors opcache=engine/cache"
FUN
__rust_doctest__package_roots_map() {
  @join "$(@map __rust_doctest__root_pair "$(__cargo__package_roots)")" ' '
}

:<<'FUN'
@map callback: one package directory as its "<crate>=<dir>" pair.

args:
  $1  Package directory (wrapped)
FUN
__rust_doctest__root_pair() {
  __rust_doctest__root_pair__dir="$(@unwrap "$1")"
  printf '%s=%s' \
    "$(toml_get "$PROJ/$__rust_doctest__root_pair__dir/Cargo.toml" package name)" \
    "$__rust_doctest__root_pair__dir"
}

:<<'FUN'
Translates results.awk's lines on stdin into the JUnit report, with the crate
directories bound so every classname is repo-relative.
FUN
__rust_doctest__junit() {
  awk \
    -f "$__rust_doctest__DIR/paths.awk" \
    -f "$__rust_doctest__DIR/junit.awk" \
    -v roots="$(__rust_doctest__package_roots_map)"
}
