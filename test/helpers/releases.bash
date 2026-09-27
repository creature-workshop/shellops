#!/usr/bin/env bash

: <<'DOC'
The releases library for a test that reads it, its config pointed at the
suite's fixture rather than the consumer file under $PROJ.

  load helpers/releases.bash
DOC

untraced import "$SHELLOPS_DIR/lib/releases/api.sh"

__releases__CONFIG_FILE="$TEST_DIR/fixtures/releases.json"
