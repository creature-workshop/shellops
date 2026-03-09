#!/usr/bin/env bash

bats_require_minimum_version 1.5.0

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHOCK_DIR="$(cd "$TEST_DIR/.." && pwd)"
export SHOCK_DIR
export PROJ="$TEST_DIR"

source "$SHOCK_DIR/.envrc"

import \
  "$SHOCK_DIR/lib/markdown.api.sh" \
  "$SHOCK_DIR/lib/releases.api.sh"

__releases_api__CONFIG_FILE="$TEST_DIR/fixtures/releases.json"

load "$TEST_DIR/lib/bats-support/load.bash"
load "$TEST_DIR/lib/bats-assert/load.bash"
