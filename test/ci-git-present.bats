#!/usr/bin/env bats
# Covers the step of a CI job that installs git before the first shellops
# command, and the script that step runs.

setup() {
  load helpers/json_setup.bash
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
}

# The step that follows the memory cap in every before_script under
# .gitlab-ci that references the cap, without duplicates.
steps_after_cap() {
  grep -rh -A1 "memory-cap, before_script" "$SHELLOPS_DIR/.gitlab-ci" \
    | grep -v -e "^--$" -e "memory-cap, before_script" \
    | sort -u
}

# Writes a command named $1 to the stubs directory. It records its arguments
# in $1.calls and succeeds.
stub_command() {
  cp "$SHELLOPS_DIR/test/fixtures/ci/recording.stub.sh" "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

# Runs git-present with the stubs directory and the system tools that are not
# git on PATH.
run_git_present() {
  ln -sf "$(command -v bash)" "$STUBS/bash"
  ln -sf "$(command -v env)" "$STUBS/env"
  ln -sf "$(command -v dirname)" "$STUBS/dirname"
  ln -sf "$(command -v cat)" "$STUBS/cat"
  ln -sf "$(command -v basename)" "$STUBS/basename"
  PATH="$STUBS" run "$SHELLOPS_DIR/.scripts/git-present"
}

@test "ci git present: every before_script that applies the memory cap installs git next" {
  run steps_after_cap
  assert_success
  assert_output "    - !reference [.git-present, before_script]"
}

@test "git-present: with git installed, it installs nothing" {
  stub_command git
  stub_command apt-get
  run_git_present
  assert_success
  [ ! -e "$STUBS/apt-get.calls" ]
}

@test "git-present: with no git, it installs git and the certificates with apt-get" {
  stub_command apt-get
  run_git_present
  assert_success
  run cat "$STUBS/apt-get.calls"
  assert_line --index 0 "update -qq"
  assert_line --index 1 "install -y -qq --no-install-recommends git ca-certificates"
}

@test "git-present: with no git and no apt-get, it fails and says the image needs git" {
  run_git_present
  assert_failure
  assert_output --partial "this image has no apt-get to install it with"
}
