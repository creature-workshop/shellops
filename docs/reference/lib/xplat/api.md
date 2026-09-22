# lib/xplat/api.sh (module)

Cross-platform helpers: anything that needs to vary by OS, architecture, or
target triple lives here.

## Public functions

### `xplat__os`

Returns the normalized OS name for the current platform.

  xplat__os
  # => linux | darwin

### `xplat__arch`

Returns the normalized CPU architecture.

Uses dpkg on Debian-based systems for accuracy (reflects multiarch config),
falls back to uname -m mapping otherwise.

  xplat__arch
  # => amd64 | arm64

### `xplat__arch_uname`

Returns the CPU architecture as reported by uname -m.
This is the canonical form used by LLVM/GNU target triples.

  xplat__arch_uname
  # => x86_64 | aarch64

### `xplat__target_triple`

Composes a target triple from its components: arch-vendor-os or arch-vendor-os-abi.

  xplat__target_triple "x86_64" "unknown" "linux" "gnu"
  # => x86_64-unknown-linux-gnu

  xplat__target_triple "aarch64" "apple" "darwin"
  # => aarch64-apple-darwin

### `xplat__host_triple`

Returns the target triple for the current host.

  xplat__host_triple
  # => x86_64-unknown-linux-gnu | aarch64-apple-darwin

### `xplat__build_triples`

Returns a JSON array of target triples from the build targets config.
Checks for a "build-targets" key in $PROJ/manifest.json first,
then falls back to lib/xplat/build_targets.default.json.

  xplat__build_triples
  # => ["x86_64-apple-darwin","aarch64-apple-darwin","x86_64-unknown-linux-gnu","aarch64-unknown-linux-gnu"]

## Private functions

- `__xplat__concat_target_triples`
- `__xplat__expand_target`
- `__xplat__arch_to_triple`
- `__xplat__resolve_build_target_config`

## Constants and variables

### `__xplat__OS` (private constant)

The operating systems this module knows a host as; xplat__os answers one and
the triple builder dispatches on it.

