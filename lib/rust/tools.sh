#!/bin/sh

import "$SHELLOPS_DIR/lib/log/api.sh"

: <<'DOC'
Asserting that provisioned Rust tooling is present.

Cargo tools and rustup components are pinned in ops.lock and installed by
`ops install`, the same as every other tool in every other ecosystem. Building
them on demand from inside an action puts an unrelated dependency tree on the
critical path of the job that needs it, and hides the pin from the lockfile that
is supposed to own it. So the functions here only assert, and every failure
names the ops.lock entry that provisions the missing piece.
DOC

: <<'DOC'
Asserts that a cargo tool is available. Returns 1 with a hint pointing at the
ops.lock entry that provisions it if it is missing.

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
Asserts that a rustup component is installed on the active toolchain. Returns 1
with a hint pointing at the ops.lock rustup entry that provisions it if it is
missing. Matches on the component's bare name, so `llvm-tools` is satisfied by
the target-suffixed `llvm-tools-x86_64-unknown-linux-gnu` rustup lists.

  rust_assert_rustup_component llvm-tools
DOC
rust_assert_rustup_component() {
  __rust_assert_rustup_component__name="${1:?usage: rust_assert_rustup_component <component>}"

  if rustup component list --installed 2>/dev/null | grep -q "^$__rust_assert_rustup_component__name"; then
    return 0
  fi

  error "rustup component $__rust_assert_rustup_component__name is not installed"
  hint "Provision it with: shell/ops install rustup"
  hint ""
  hint "Add it to the rustup entry in your ops.lock first:"
  hint ""
  hint '  "script": {'
  hint '    "rustup": {'
  hint "      \"components\": [\"rustfmt\", \"clippy\", \"$__rust_assert_rustup_component__name\"]"
  hint '    }'
  hint '  }'
  return 1
}
