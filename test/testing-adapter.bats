#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
}

# Dummy adapters defined at file top level so they are visible to the registry
# and to the `run` subshell. "demo", "alpha", and "zeta" satisfy the full
# contract (run_selected/run_all/suite_schema/suite_defaults); "partial" defines
# only one member; "ghost" defines none; "noschema" defines everything but
# suite_schema, to exercise the schema member of the contract specifically.

demo_run_selected() { shift; echo "selected: $*"; }
demo_run_all() { echo "all"; }
demo_suite_schema() { echo '{"properties":{"runner":{"const":"demo"}},"additionalProperties":false}'; }
demo_suite_defaults() { echo '{"runner":"demo"}'; }

alpha_run_selected() { :; }
alpha_run_all() { :; }
alpha_suite_schema() { echo '{"properties":{"runner":{"const":"alpha"}},"additionalProperties":false}'; }
alpha_suite_defaults() { echo '{"runner":"alpha"}'; }

zeta_run_selected() { :; }
zeta_run_all() { :; }
zeta_suite_schema() { echo '{"properties":{"runner":{"const":"zeta"}},"additionalProperties":false}'; }
zeta_suite_defaults() { echo '{"runner":"zeta"}'; }

partial_run_all() { :; }

noschema_run_selected() { :; }
noschema_run_all() { :; }
noschema_suite_defaults() { echo '{"runner":"noschema"}'; }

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

@test "register_adapter: rejects a runner missing the suite_schema contract member" {
  run testing_register_adapter "noschema"
  assert_failure
  assert_output --partial "noschema_suite_schema"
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

  run testing_run "demo" "{}"
  assert_success
  assert_output "all"
}

@test "run: dispatches to run_selected when files are given" {
  testing_register_adapter "demo"

  run testing_run "demo" "{}" "a.bats" "b.bats"
  assert_success
  assert_output "selected: a.bats b.bats"
}

@test "run: fails when the adapter id is not registered" {
  run testing_run "missing" "{}"
  assert_failure
  assert_output --partial "no adapter registered"
}
