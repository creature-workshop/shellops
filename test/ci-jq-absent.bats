#!/usr/bin/env bats
# Covers the step of a CI job that fails when the job has a jq, and the
# script that step runs.

setup() {
  load helpers/json_setup.bash
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
}

# Writes a command named $1 to the stubs directory. It records its arguments
# in $1.calls and succeeds.
stub_command() {
  cp "$SHELLOPS_DIR/test/fixtures/ci/recording.stub.sh" "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

# Runs jq-absent with the stubs directory and the system tools it needs on
# PATH, and nothing else.
run_jq_absent() {
  ln -sf "$(command -v bash)" "$STUBS/bash"
  ln -sf "$(command -v env)" "$STUBS/env"
  ln -sf "$(command -v dirname)" "$STUBS/dirname"
  ln -sf "$(command -v cat)" "$STUBS/cat"
  ln -sf "$(command -v basename)" "$STUBS/basename"
  PATH="$STUBS" run "$SHELLOPS_DIR/.scripts/jq-absent"
}

@test "ci jq absent: both presets run the check after they install their tools" {
  run grep -A1 '^    - ./cli/install ' "$SHELLOPS_DIR/.gitlab-ci/presets/shellops.yml"
  assert_success
  assert_line --index 1 "    - ./.scripts/jq-absent"
  assert_line --index 4 "    - ./.scripts/jq-absent"
}

@test "ci jq absent: no job installs jq" {
  run grep -rnE 'cli/install .*\bjq\b' "$SHELLOPS_DIR/.gitlab-ci" "$SHELLOPS_DIR/.forgejo"
  assert_failure
  assert_output ""
}

@test "jq-absent: with no jq on the PATH, it succeeds and prints nothing" {
  run_jq_absent
  assert_success
  assert_output ""
}

@test "jq-absent: with a jq on the PATH, it fails and says where the jq is" {
  stub_command jq
  run_jq_absent
  assert_failure
  assert_output --partial "jq is installed at $STUBS/jq"
  assert_output --partial "shellops runs without jq"
}
