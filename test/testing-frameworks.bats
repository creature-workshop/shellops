#!/usr/bin/env bats

# Loading runners by scanning for their plugin files
# (lib/testing/frameworks.sh, testing__load_runner in adapter.sh). A plugin
# file defines its @runner.<id> contract and nothing else; the loader finds it
# by name and loads it.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/testing/api.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks.sh"

  TEST_TMP="$(mktemp -d)"
  export TEST_TMP
}

teardown() {
  rm -rf "${TEST_TMP:-}"
  return 0
}

# A plugin tree holding one runner, <id>, whose file defines the contract and
# nothing else; with "partial", one that lacks run_all.
make_plugin() {
  mkdir -p "$TEST_TMP/frameworks/$1"
  cat > "$TEST_TMP/frameworks/$1/$1.runner.op.sh" <<PLUGIN
#!/usr/bin/env bash
@runner.$1() {
  @run_selected() { echo "selected: \$*"; }
  $([ "${2:-}" = partial ] || printf '@run_all() { echo all; }')
  @suite_schema() { echo '{"properties":{"runner":{"const":"$1"}},"additionalProperties":false}'; }
  @suite_defaults() { echo '{"runner":"$1"}'; }
}
PLUGIN
}

@test "frameworks: importing the module loads every runner under lib/testing/frameworks" {
  run testing__adapter_ids
  assert_success
  assert_struct '["bats","cargo","llvm_cov","nextest","node_test","playwright","pytest","rust_doctest","tarpaulin","unittest","vitest"]'
}

@test "runner_id_of: the filename without its .runner.op.sh suffix" {
  run testing__runner_id_of lib/testing/frameworks/nextest/nextest.runner.op.sh
  assert_output "nextest"
}

@test "load_runners: finds a plugin by its filename and loads it under that id" {
  make_plugin zzz

  run testing__load_runners "$TEST_TMP/frameworks"
  assert_success

  testing__load_runners "$TEST_TMP/frameworks"
  assert_equal "$(testing__adapter_registered zzz)" true
  run zzz_run_selected '{}' a b
  assert_output "selected: {} a b"
}

@test "load_runners: a plugin missing a required method fails the load, naming it" {
  make_plugin ppp partial

  run testing__load_runners "$TEST_TMP/frameworks"
  assert_failure
  assert_output --partial "run_all"
}

@test "load_runner: loading a registered runner again is a no-op" {
  make_plugin yyy
  testing__load_runners "$TEST_TMP/frameworks"
  before="$(testing__adapter_ids)"

  run testing__load_runner yyy
  assert_success
  assert_equal "$(testing__adapter_ids)" "$before"
}
