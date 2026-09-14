#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/rust/api.sh"

rm -f "$(rustup_cargo_home)/bin/cargo-binstall"
