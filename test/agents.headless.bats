#!/usr/bin/env bats
# Covers the headless base the in-process CLI adaptors share, at the seams the
# adaptors' own suites do not reach: the context an adaptor is known by, where
# a run's state goes, the refusal without a key, the argument list growing one
# option at a time, and the run that ends up in its own working directory with
# the exit code written last.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/headless/api.sh"
  CONTEXT="$(agents__headless__context example-cli EXAMPLE_API_KEY)"
  STATE="$BATS_TEST_TMPDIR/state"
  @obj OPTS '.api_key' 'a-key' '."example-cli".state_dir' "$STATE"
}

# Reads the run directory $1 until it records an exit code, and prints it.
settled_exit() {
  for _ in $(seq 1 60); do
    if [ -f "$1/exit" ]; then
      cat "$1/exit"
      return 0
    fi
    sleep 0.1
  done
  printf 'never\n'
}

@test "agents__headless__context: an adaptor is its id, its key variable and the schema beside its plugin" {
  @get at1 "$CONTEXT" '.id'
  assert_equal "$at1" "example-cli"
  @get at2 "$CONTEXT" '.token_env'
  assert_equal "$at2" "EXAMPLE_API_KEY"
  @get at3 "$CONTEXT" '.schema'
  assert_equal "$at3" "$SHELLOPS_DIR/lib/agents/example-cli/options.schema.json"
}

@test "agents__headless__state_dir: the block's state_dir, else the adaptor's own directory under the project cache" {
  assert_equal "$(agents__headless__state_dir "$CONTEXT" "$OPTS")" "$STATE"
  assert_equal "$(agents__headless__run_dir "$CONTEXT" "$OPTS" agent-1 run-2)" "$STATE/agent-1/run-2"
  @obj at4
  assert_equal "$(agents__headless__state_dir "$CONTEXT" "$at4")" "$PROJ/.ops/cache/agents/example-cli"
}

@test "agents__headless__require_key: prints the key the options carry, and without one refuses naming the adaptor's variable" {
  run agents__headless__require_key "$CONTEXT" "$OPTS"
  assert_output "a-key"
  @obj at5
  run agents__headless__require_key "$CONTEXT" "$at5"
  assert_failure
  assert_output --partial "example-cli: no key in the options; set EXAMPLE_API_KEY"
}

@test "agents__headless__with_model, agents__headless__with_option and agents__headless__with_switch: an option that is not set adds nothing" {
  @set set "$OPTS" '.model' 'a-model' '."example-cli".effort' 'high' '."example-cli".bare' true
  @arr at6 run
  args="$(agents__headless__with_model "$at6" "$set")"
  args="$(agents__headless__with_option "$args" "$CONTEXT" "$set" effort --effort)"
  args="$(agents__headless__with_switch "$args" "$CONTEXT" "$set" bare --bare)"
  assert_equal "$(jq -c . <<< "$args")" '["run","--model","a-model","--effort","high","--bare"]'
  @arr at7 run
  args="$(agents__headless__with_model "$at7" "$OPTS")"
  args="$(agents__headless__with_option "$args" "$CONTEXT" "$OPTS" effort --effort)"
  @set at8 "$OPTS" '."example-cli".bare' false
  args="$(agents__headless__with_switch "$args" "$CONTEXT" "$at8" bare --bare)"
  assert_equal "$(jq -c . <<< "$args")" '["run"]'
}

@test "agents__headless__start: the command runs in the run's own working directory, under the adaptor's key variable, with the prompt beside it and the exit code written last" {
  export HEADLESS_STUB_EXIT=7
  dir="$STATE/agent-1/run-1"
  cwd="$BATS_TEST_TMPDIR/elsewhere"
  mkdir -p "$cwd"
  @obj run '.dir' "$dir" '.prompt' 'a prompt' '.cwd' "$cwd" '.key' 'a-key'
  @arr at9 "$TEST_DIR/fixtures/agents/headless.stub.sh" --flag 'two words'
  agents__headless__start "$CONTEXT" "$run" "$at9"
  assert_equal "$(settled_exit "$dir")" "7"
  assert_equal "$(cat "$dir/prompt")" "a prompt"
  assert_equal "$(sed -n 1p "$dir/out")" "$cwd"
  assert_equal "$(sed -n 2p "$dir/out")" "a-key"
  assert_equal "$(sed -n 3p "$dir/out")" "--flag two words"
  @get at10 "$(agents__headless__get_run "$CONTEXT" "$OPTS" agent-1 run-1)" '.status'
  assert_equal "$at10" "ERROR"
}
