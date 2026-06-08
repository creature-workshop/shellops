#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

# Dummy adapters defined at file top level so they are visible to the registry
# and to the `run` subshell. "demo", "alpha", and "zeta" satisfy the contract;
# "partial" defines only one of the two contract functions; "ghost" defines
# neither.

demo_run_selected() { echo "selected: $*"; }
demo_run_all() { echo "all"; }

alpha_run_selected() { :; }
alpha_run_all() { :; }

zeta_run_selected() { :; }
zeta_run_all() { :; }

partial_run_all() { :; }

# ==========================================================================
# testing_register_adapter
# ==========================================================================

@test "register_adapter: registers an adapter defining both contract functions" {
  run testing_register_adapter "demo"
  assert_success
}

@test "register_adapter: rejects an adapter with no contract functions" {
  run testing_register_adapter "ghost"
  assert_failure
  assert_output --partial "ghost_run_selected"
  assert_output --partial "ghost_run_all"
}

@test "register_adapter: rejects an adapter missing one contract function" {
  run testing_register_adapter "partial"
  assert_failure
  assert_output --partial "partial_run_selected"
}

# ==========================================================================
# testing_adapter_registered
# ==========================================================================

@test "adapter_registered: true after a successful registration" {
  testing_register_adapter "demo"

  run testing_adapter_registered "demo"
  assert_success
}

@test "adapter_registered: false for an unknown adapter" {
  run testing_adapter_registered "nope"
  assert_failure
}

# ==========================================================================
# testing_adapter_ids
# ==========================================================================

@test "adapter_ids: empty array when nothing is registered" {
  run testing_adapter_ids
  assert_success
  assert_output '[]'
}

@test "adapter_ids: returns registered ids sorted" {
  testing_register_adapter "demo"
  testing_register_adapter "zeta"
  testing_register_adapter "alpha"

  run testing_adapter_ids
  assert_success
  assert_output '["alpha","demo","zeta"]'
}

# ==========================================================================
# testing_run
# ==========================================================================

@test "run: dispatches to run_all when no files are given" {
  testing_register_adapter "demo"

  run testing_run "demo"
  assert_success
  assert_output "all"
}

@test "run: dispatches to run_selected when files are given" {
  testing_register_adapter "demo"

  run testing_run "demo" "a.bats" "b.bats"
  assert_success
  assert_output "selected: a.bats b.bats"
}

@test "run: fails when the adapter id is not registered" {
  run testing_run "missing"
  assert_failure
  assert_output --partial "no adapter registered"
}
