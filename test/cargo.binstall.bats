#!/usr/bin/env bats
# lib/cargo/binstall/_tool.sh as transcript goldens: each fileset under
# test/fixtures/goldens/cargo-binstall is one test. Its calls run through
# test/tool-install-transcript.sh with the archive install stubbed, so no
# network, and the transcript is checked against the fileset's
# expected.txt, which UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/cargo-binstall"

# The transcript of one fileset's calls over the fragment.
transcript() {
  bash "$TEST_DIR/tool-install-transcript.sh" \
    "$GOLDEN_FIXTURES/$1/calls.txt" \
    lib/cargo/binstall/_tool.sh
}

golden__register transcript
