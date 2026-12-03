#!/usr/bin/env bash

: <<'DOC'
The releases library for a test that reads it. Its config is the suite's
fixture repository rather than $PROJ, merged over a default with no groups,
so the groups a test sees are the fixture's own.

  load helpers/releases.bash
DOC

untraced import "$SHELLOPS_DIR/lib/releases/api.sh"

__releases__CONFIG_ROOT="$TEST_DIR/fixtures/releases"
__releases__DEFAULT_CONFIG="$TEST_DIR/fixtures/releases/releases.default.json"
