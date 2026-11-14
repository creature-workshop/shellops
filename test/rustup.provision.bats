#!/usr/bin/env bats
# rustup__provision as transcript goldens: each fileset under
# test/fixtures/goldens/rustup-provision is one test. Its calls run through
# test/tool-install-transcript.sh over lib/rustup/api.sh, with rustup, the
# toolchain install and the offer to the shell rc file stubbed, and the
# transcript is checked against the fileset's expected.txt, which
# UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/rustup-provision"

# The transcript of one fileset's calls over the library.
transcript() {
  bash "$TEST_DIR/tool-install-transcript.sh" \
    "$GOLDEN_FIXTURES/$1/calls.txt" \
    lib/rustup/api.sh
}

golden__register transcript
