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

# "capped" reports the cap it runs under, so a test can read what the
# registry hands a runner.
capped_run_selected() { shift; sh -c 'ulimit -v'; }
capped_run_all() { sh -c 'ulimit -v'; }
capped_suite_schema() { echo '{"properties":{"runner":{"const":"capped"}},"additionalProperties":false}'; }
capped_suite_defaults() { echo '{"runner":"capped"}'; }

@test "register_adapter: registers an adapter defining both contract functions" {
  run testing__register_adapter "demo"
  assert_success
}

@test "register_adapter: rejects an adapter with no contract functions" {
  run testing__register_adapter "ghost"
  assert_failure
  assert_output --partial "ghost_run_selected"
  assert_output --partial "ghost_run_all"
}

@test "register_adapter: rejects an adapter missing one contract function" {
  run testing__register_adapter "partial"
  assert_failure
  assert_output --partial "partial_run_selected"
}

@test "register_adapter: rejects a runner missing the suite_schema contract member" {
  run testing__register_adapter "noschema"
  assert_failure
  assert_output --partial "noschema_suite_schema"
}

@test "adapter_registered: true after a successful registration" {
  testing__register_adapter "demo"

  assert_equal "$(testing__adapter_registered "demo")" true
}

@test "adapter_registered: false for an unknown adapter" {
  assert_equal "$(testing__adapter_registered "nope")" false
}

@test "adapter_ids: empty array when nothing is registered" {
  run testing__adapter_ids
  assert_success
  assert_struct '[]'
}

@test "adapter_ids: returns registered ids sorted" {
  testing__register_adapter "demo"
  testing__register_adapter "zeta"
  testing__register_adapter "alpha"

  run testing__adapter_ids
  assert_success
  assert_struct '["alpha","demo","zeta"]'
}

@test "run: dispatches to run_all when no files are given" {
  testing__register_adapter "demo"

  run testing__run "demo" "{}"
  assert_success
  assert_output "all"
}

@test "run: dispatches to run_selected when files are given" {
  testing__register_adapter "demo"

  run testing__run "demo" "{}" "a.bats" "b.bats"
  assert_success
  assert_output "selected: a.bats b.bats"
}

@test "run: fails when the adapter id is not registered" {
  run testing__run "missing" "{}"
  assert_failure
  assert_output --partial "no adapter registered"
}

@test "run: the runner runs under the per-process memory cap" {
  testing__register_adapter "capped"

  SHELLOPS_MEMORY_CAP_KB=204800 run testing__run "capped" "{}" "a.bats"
  assert_success
  assert_output "204800"
}

@test "run: the cap is the runner's, and the caller keeps the cap it had" {
  testing__register_adapter "capped"
  before="$(sh -c 'ulimit -v')"

  SHELLOPS_MEMORY_CAP_KB=204800 testing__run "capped" "{}" >/dev/null
  run sh -c 'ulimit -v'
  assert_output "$before"
}

# A coverage-measuring adapter: the whole contract plus the optional
# coverage_summary method.
measured_run_selected() { :; }
measured_run_all() { :; }
measured_suite_schema() { echo '{"properties":{"runner":{"const":"measured"}},"additionalProperties":false}'; }
measured_suite_defaults() { echo '{"runner":"measured"}'; }
measured_coverage_summary() { @get __measured_suite_defaults__suite "$1" '.suite'; echo "summary for $__measured_suite_defaults__suite"; }

@test "coverage_summary: dispatches to the runner's optional method with the suite config" {
  testing__register_adapter measured

  @obj runner '.runner' measured '.suite' unit
  run testing__coverage_summary measured "$runner"
  assert_success
  assert_output "summary for unit"
}

@test "coverage_summary: fails for a runner that measures no coverage" {
  testing__register_adapter demo

  @obj runner '.runner' demo
  run testing__coverage_summary demo "$runner"
  assert_failure
  assert_output --partial "measures no coverage"
}

@test "coverage_summary: fails for an unregistered runner" {
  @obj empty
  run testing__coverage_summary ghost "$empty"
  assert_failure
}

@test "effective_suites: records each suite's name and runner on its config" {
  testing__register_adapter demo

  @obj unit '.runner' demo
  @obj first '.unit' "$unit"
  effective="$(testing__effective_suites "$first")"
  @get suite "$effective" '.unit.suite'
  assert_equal "$suite" "unit"
  @get runner "$effective" '.unit.runner'
  assert_equal "$runner" "demo"
}

# An adapter whose coverage_summary method fails, so the dispatch's status
# passthrough can be asserted.
failing_run_selected() { :; }
failing_run_all() { :; }
failing_suite_schema() { echo '{"properties":{"runner":{"const":"failing"}},"additionalProperties":false}'; }
failing_suite_defaults() { echo '{"runner":"failing"}'; }
failing_coverage_summary() { echo "no report"; return 1; }

@test "coverage_summary: a failing method fails the dispatch and keeps its output" {
  testing__register_adapter failing

  @obj runner '.runner' failing
  run testing__coverage_summary failing "$runner"
  assert_failure
  assert_output "no report"
}

@test "effective_suites: a suite naming no runner takes its key as runner and suite" {
  testing__register_adapter demo

  @obj no_demo
  @obj demo '.demo' "$no_demo"
  effective="$(testing__effective_suites "$demo")"
  @get runner "$effective" '.demo.runner'
  assert_equal "$runner" "demo"
  @get suite "$effective" '.demo.suite'
  assert_equal "$suite" "demo"
}

@test "effective_suites: manifest overrides survive and the suite name is stamped" {
  testing__register_adapter demo

  @obj unit '.runner' demo '.root' custom
  @obj first '.unit' "$unit"
  effective="$(testing__effective_suites "$first")"
  @get root "$effective" '.unit.root'
  assert_equal "$root" "custom"
  @get suite "$effective" '.unit.suite'
  assert_equal "$suite" "unit"
}

@test "effective_suites: two suites on one runner keep their own names" {
  testing__register_adapter demo

  @obj fast '.runner' demo
  @obj slow '.runner' demo
  @obj first '.fast' "$fast" '.slow' "$slow"
  effective="$(testing__effective_suites "$first")"
  @get suite "$effective" '.fast.suite'
  assert_equal "$suite" "fast"
  @get slow_suite "$effective" '.slow.suite'
  assert_equal "$slow_suite" "slow"
}

# A runner keyed by package for the escape join, beside the file-keyed ones
# above that define neither optional method.
pkg_run_selected() { :; }
pkg_run_all() { :; }
pkg_suite_schema() { echo '{"properties":{"runner":{"const":"pkg"}},"additionalProperties":false}'; }
pkg_suite_defaults() { echo '{"runner":"pkg"}'; }
pkg_escape_key() { @get __pkg_suite_defaults__suite "$1" '.suite'; echo "package for $__pkg_suite_defaults__suite"; }
pkg_selected_packages() { shift; echo "packages for: $*"; }
pkg_junit_path() { @get __pkg_selected_packages__suite "$1" '.suite'; echo "/reports/$__pkg_selected_packages__suite/junit.xml"; }

@test "runner_escape_key: a runner without the method joins by file path" {
  run testing__runner_escape_key demo '{"suite":"unit"}'
  assert_success
  assert_output "file-path"
}

@test "runner_escape_key: a runner with the method names its own key, reading the suite config" {
  run testing__runner_escape_key pkg '{"suite":"engine"}'
  assert_success
  assert_output "package for engine"
}

@test "runner_selected_packages: a runner without the method has no packages" {
  run testing__runner_selected_packages demo '{}' test/a.bats
  assert_success
  assert_struct '[]'
}

@test "runner_selected_packages: a runner with the method answers for the suite config and files" {
  run testing__runner_selected_packages pkg '{"runner":"pkg"}' crates/a/src/lib.rs crates/b/src/lib.rs
  assert_success
  assert_output "packages for: crates/a/src/lib.rs crates/b/src/lib.rs"
}

@test "runner_junit_path: a runner without the method leaves no report" {
  run testing__runner_junit_path demo '{"suite":"unit"}'
  assert_success
  assert_output ""
}

@test "runner_junit_path: a runner with the method names the suite's report" {
  run testing__runner_junit_path pkg '{"suite":"engine"}'
  assert_success
  assert_output "/reports/engine/junit.xml"
}
