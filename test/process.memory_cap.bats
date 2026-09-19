#!/usr/bin/env bats
# Covers lib/process/memory_cap.sh: the cap a hook command or a test runner
# runs under, and that a process which runs away dies alone under it.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/process/memory_cap.sh"
}

@test "process__memory_cap__kb: 4 GB when nothing sets it" {
  unset SHELLOPS_MEMORY_CAP_KB

  run process__memory_cap__kb
  assert_success
  assert_output "4194304"
}

@test "process__memory_cap__kb: SHELLOPS_MEMORY_CAP_KB when set" {
  SHELLOPS_MEMORY_CAP_KB=204800 run process__memory_cap__kb
  assert_success
  assert_output "204800"
}

@test "process__memory_cap__run: the command runs under the cap" {
  SHELLOPS_MEMORY_CAP_KB=204800 run process__memory_cap__run sh -c 'ulimit -v'
  assert_success
  assert_output "204800"
}

@test "process__memory_cap__run: the caller keeps the cap it had" {
  before="$(sh -c 'ulimit -v')"

  SHELLOPS_MEMORY_CAP_KB=204800 process__memory_cap__run true
  run sh -c 'ulimit -v'
  assert_output "$before"
}

@test "process__memory_cap__run: output and exit status pass through" {
  run process__memory_cap__run sh -c 'echo ran; exit 3'
  assert_failure 3
  assert_output "ran"
}

@test "process__memory_cap__run: an awk that runs away dies alone, with its own error" {
  SHELLOPS_MEMORY_CAP_KB=204800 run process__memory_cap__run awk -f "$SHELLOPS_DIR/lib/process/memory_cap.fixture.awk"
  assert_failure 2
  assert_output --partial "out of memory"
}
