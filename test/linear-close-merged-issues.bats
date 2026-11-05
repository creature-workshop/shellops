#!/usr/bin/env bats
# The cases of actions/linear/close-merged-issues as transcript goldens: each
# fileset under test/fixtures/goldens/close-merged-issues is one test. Its
# calls run through test/linear-close-merged-issues-transcript.sh over the
# action with Linear, the forge and the clock stubbed, and the transcript is
# checked against the fileset's expected.txt, which UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/close-merged-issues"

# The transcript of one fileset's calls over the action.
transcript() {
  bash "$TEST_DIR/linear-close-merged-issues-transcript.sh" "$GOLDEN_FIXTURES/$1/calls.txt"
}

golden__register transcript
