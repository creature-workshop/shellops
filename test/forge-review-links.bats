#!/usr/bin/env bats
# The page URL of a code review, read and written on each forge, and the one
# word for its state, as transcript goldens: each fileset under
# test/fixtures/goldens/forge-review-links is one test. Its calls run through
# test/forge-review-links-transcript.sh over the forge facade, and the
# transcript is checked against the fileset's expected.txt, which
# UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/json_setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/forge-review-links"

# The transcript of one fileset's calls over the facade.
transcript() {
  bash "$TEST_DIR/forge-review-links-transcript.sh" "$GOLDEN_FIXTURES/$1/calls.txt"
}

golden__register transcript
