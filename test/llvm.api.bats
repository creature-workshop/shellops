#!/usr/bin/env bats
# lib/llvm as transcript goldens: each fileset under
# test/fixtures/goldens/llvm is one test. Its calls run through
# test/tool-install-transcript.sh over lib/llvm/api.sh and
# lib/llvm/_tool.sh, with the system's packages and llvm-strip stubbed, and
# the transcript is checked against the fileset's expected.txt, which
# UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/llvm"

# The transcript of one fileset's calls over the library.
transcript() {
  bash "$TEST_DIR/tool-install-transcript.sh" \
    "$GOLDEN_FIXTURES/$1/calls.txt" \
    lib/llvm/api.sh \
    lib/llvm/_tool.sh
}

golden__register transcript
