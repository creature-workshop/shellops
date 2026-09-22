# lib/zigbuild/api.sh (module)

Cross-compilation API built on Zig and cargo-zigbuild.

Provides Zig toolchain installation, cargo-zigbuild invocation for
individual or batched target triples, and cross-arch binary stripping
via zig objcopy.

## Public functions

### `zigbuild__install_zig`

Downloads and extracts a Zig binary release for the host platform.
Sets ZIG_DIR in the environment and adds it to PATH.

  zigbuild__install_zig
  zigbuild__install_zig "0.16.0"

### `zigbuild__uninstall_zig`

Removes a Zig installation for the given version.

  zigbuild__uninstall_zig "0.16.0"

### `zigbuild__add_targets`

Adds the Rust standard library stub for each target triple via rustup.

  zigbuild__add_targets '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'

### `zigbuild__build`

Builds a Rust project for a single target triple via cargo zigbuild.

  zigbuild__build "x86_64-apple-darwin"
  zigbuild__build "aarch64-unknown-linux-gnu" --no-default-features

Extra arguments are forwarded to cargo zigbuild.

### `zigbuild__build_all`

Builds for every triple in a JSON array, forwarding extra cargo flags.

  zigbuild__build_all '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'
  zigbuild__build_all '["x86_64-apple-darwin"]' --no-default-features

### `zigbuild__strip`

Strips a binary of debug symbols. Detects Mach-O vs ELF and picks
the right tool: llvm-strip for Darwin, zig objcopy for ELF, with
fallbacks to each other and system strip.

  zigbuild__strip "target/x86_64-apple-darwin/release/mybin" "x86_64-apple-darwin"

### `zigbuild__strip_all`

Strips debug symbols from a binary across all target triples.

  zigbuild__strip_all "mybin" '["x86_64-apple-darwin","aarch64-unknown-linux-gnu"]'

## Private functions

- `__zigbuild__zig_already_installed`
- `__zigbuild__zig_home`
- `__zigbuild__zig_install_dir`
- `__zigbuild__zig_tarball_name`
- `__zigbuild__zig_os`
- `__zigbuild__download_and_extract`
- `__zigbuild__export_zig_env`
- `__zigbuild__add_one_target`
- `__zigbuild__build_one`
- `__zigbuild__is_darwin_triple`
- `__zigbuild__strip_macho`
- `__zigbuild__strip_elf`
- `__zigbuild__strip_one`

