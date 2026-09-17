#!/usr/bin/env bats
# Covers the headless base the in-process CLI adaptors share, at the seams the
# adaptors' own suites do not reach: the context an adaptor is known by, where
# a run's state goes, the refusal without a key, the argument list growing one
# option at a time, and the run that ends up in its own working directory with
# the exit code written last.

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/headless/api.sh"
  CONTEXT="$(headless__context example-cli EXAMPLE_API_KEY)"
  STATE="$BATS_TEST_TMPDIR/state"
  OPTS="$(@obj '.api_key' 'a-key' '."example-cli".state_dir' "$STATE")"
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

@test "headless__context: an adaptor is its id, its key variable and the schema beside its plugin" {
  assert_equal "$(@get "$CONTEXT" '.id')" "example-cli"
  assert_equal "$(@get "$CONTEXT" '.token_env')" "EXAMPLE_API_KEY"
  assert_equal "$(@get "$CONTEXT" '.schema')" "$SHELLOPS_DIR/lib/agents/example-cli/options.schema.json"
}

@test "headless__state_dir: the block's state_dir, else the adaptor's own directory under the project cache" {
  assert_equal "$(headless__state_dir "$CONTEXT" "$OPTS")" "$STATE"
  assert_equal "$(headless__run_dir "$CONTEXT" "$OPTS" agent-1 run-2)" "$STATE/agent-1/run-2"
  assert_equal "$(headless__state_dir "$CONTEXT" "$(@obj)")" "$PROJ/.ops/cache/agents/example-cli"
}

@test "headless__require_key: prints the key the options carry, and without one refuses naming the adaptor's variable" {
  run headless__require_key "$CONTEXT" "$OPTS"
  assert_output "a-key"
  run headless__require_key "$CONTEXT" "$(@obj)"
  assert_failure
  assert_output --partial "example-cli: no key in the options; set EXAMPLE_API_KEY"
}

@test "headless__with_model, headless__with_option and headless__with_switch: an option that is not set adds nothing" {
  set="$(@set "$OPTS" '.model' 'a-model' '."example-cli".effort' 'high' '."example-cli".bare' true)"
  args="$(headless__with_model "$(@arr run)" "$set")"
  args="$(headless__with_option "$args" "$CONTEXT" "$set" effort --effort)"
  args="$(headless__with_switch "$args" "$CONTEXT" "$set" bare --bare)"
  assert_equal "$(jq -c . <<< "$args")" '["run","--model","a-model","--effort","high","--bare"]'
  args="$(headless__with_model "$(@arr run)" "$OPTS")"
  args="$(headless__with_option "$args" "$CONTEXT" "$OPTS" effort --effort)"
  args="$(headless__with_switch "$args" "$CONTEXT" "$(@set "$OPTS" '."example-cli".bare' false)" bare --bare)"
  assert_equal "$(jq -c . <<< "$args")" '["run"]'
}

@test "headless__start: the command runs in the run's own working directory, under the adaptor's key variable, with the prompt beside it and the exit code written last" {
  export HEADLESS_STUB_EXIT=7
  dir="$STATE/agent-1/run-1"
  cwd="$BATS_TEST_TMPDIR/elsewhere"
  mkdir -p "$cwd"
  run="$(@obj '.dir' "$dir" '.prompt' 'a prompt' '.cwd' "$cwd" '.key' 'a-key')"
  headless__start "$CONTEXT" "$run" "$(@arr "$TEST_DIR/fixtures/agents/headless.stub.sh" --flag 'two words')"
  assert_equal "$(settled_exit "$dir")" "7"
  assert_equal "$(cat "$dir/prompt")" "a prompt"
  assert_equal "$(sed -n 1p "$dir/out")" "$cwd"
  assert_equal "$(sed -n 2p "$dir/out")" "a-key"
  assert_equal "$(sed -n 3p "$dir/out")" "--flag two words"
  assert_equal "$(@get "$(headless__get_run "$CONTEXT" "$OPTS" agent-1 run-1)" '.status')" "ERROR"
}
