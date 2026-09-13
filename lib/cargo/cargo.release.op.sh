#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/cargo/release.sh"

:<<'DOC'
The cargo release adaptor: one release plugin (ADR 000008). See
lib/ecosystems/api.sh for what the roles mean.
DOC
@release.cargo() {
  @summary() {
    printf '%s\n' "A Rust crate or workspace whose version follows the release."
  }

  @sync_version() {
    __cargo_release__sync_version "$1"
  }

  @version_files() {
    __cargo_release__version_files
  }
}
