# lib/rust/api.sh (module)

The Rust module, importable on its own: a caller reaches every rust_<op> from
this file. The toolchain's homes and installers live in lib/rustup/api.sh,
fuzzing in lib/rust/fuzz.sh, and tool presence is asserted by
lib/rust/tools.sh; the cargo checks CI runs over a workspace are defined here.
Coverage is a TIA runner concern: see lib/testing/frameworks/{tarpaulin,llvm_cov}
and lib/coverage/api.sh.

## Public functions

### `rust__fmt_check`

*Undocumented.*

### `rust__clippy_workspace`

*Undocumented.*

### `rust__test_workspace`

*Undocumented.*

### `rust__audit`

*Undocumented.*

### `rust__shared_lib_filename`

Returns the platform-appropriate shared library filename for a given name.

  rust__shared_lib_filename godot
  # => libgodot.so  (Linux)
  # => libgodot.dylib (macOS)

## Private functions


