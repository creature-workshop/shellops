# lib/rust/tools.sh (module)

Asserting that provisioned Rust tooling is present.

Cargo tools and rustup components are pinned in ops.lock and installed by
`ops install` (lib/self/assert.sh owns the assert-don't-build rationale).
rust__assert_rustup_component keeps its own hint block: it suggests editing the
components array inside the existing rustup entry, not adding a whole entry,
which is a shape self__hint_lock_entry does not render.

## Public functions

### `rust__assert_cargo_tool`

Asserts that a cargo tool is available. Returns 1 with a hint pointing at the
ops.lock entry that provisions it if it is missing.

  rust__assert_cargo_tool cargo-tarpaulin

### `rust__assert_rustup_component`

Asserts that a rustup component is installed on the active toolchain. Returns 1
with a hint pointing at the ops.lock rustup entry that provisions it if it is
missing. Matches on the component's bare name, so `llvm-tools` is satisfied by
the target-suffixed `llvm-tools-x86_64-unknown-linux-gnu` rustup lists.

  rust__assert_rustup_component llvm-tools

## Private functions


