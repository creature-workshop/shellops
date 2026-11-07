#!/usr/bin/env bats
# The credential section of git's configuration and the helper git runs, as
# transcript goldens: each fileset under test/fixtures/goldens/git-credential
# is one test. Its calls run through test/git-credential-transcript.sh in a
# throwaway repository with a throwaway global git configuration, and the
# transcript is checked against the fileset's expected.txt, which
# UPDATE_GOLDENS=1 rewrites.

bats_require_minimum_version 1.5.0

load helpers/setup.bash
load "$SHELL_GOLDENS_DIR/shell/golden/bats.sh"

GOLDEN_FIXTURES="$TEST_DIR/fixtures/goldens/git-credential"

# The transcript of one fileset's calls.
transcript() {
  bash "$TEST_DIR/git-credential-transcript.sh" "$GOLDEN_FIXTURES/$1/calls.txt"
}

golden__register transcript
