#!/usr/bin/env bats
# The Linear client's calls as transcript goldens: each fileset under
# test/fixtures/goldens/linear-api is one test. Its calls run through
# test/linear-api-transcript.sh with HTTP stubbed, and the transcript is
# checked against the fileset's expected.txt, which UPDATE_GOLDENS=1
# rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/linear-api"

# The transcript of one fileset's calls over the client.
transcript() {
  bash "$TEST_DIR/linear-api-transcript.sh" "$GOLDEN_FIXTURES/$1/calls.txt"
}

golden__register transcript
