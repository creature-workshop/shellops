#!/usr/bin/env bats
# Covers the cursor-cli adaptor against a stub CLI on the PATH: the chat a
# run creates and the headless command line it starts (workspace, chat,
# force, model, prompt, key), the stdin the chat is created without, the
# CLI ended once it has printed the chat's id, the
# record read back while the process runs
# and once it ends, the reviews parsed out of its output, the cancel that
# ends the process group, the followup on the same chat, the listings newest
# first, the archive, the artifacts, the models, the refusal of an option
# cursor-cli does not understand, the refusal without a key, and the @agent
# contract the adaptor is authored as.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  import \
    "$SHELLOPS_DIR/lib/agents/api.sh" \
    "$SHELLOPS_DIR/lib/process/api.sh"
  manifest__get() { printf ''; }
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  cp "$TEST_DIR/fixtures/agents/agent.stub.sh" "$STUBS/agent"
  export PATH="$STUBS:$PATH"
  export AGENT_STUB_LOG="$BATS_TEST_TMPDIR/agent.log"
  : > "$AGENT_STUB_LOG"
  rm -f "$AGENT_STUB_LOG.stdin" "$AGENT_STUB_LOG.chat_pid"
  unset AGENT_STUB_RELEASE AGENT_STUB_REPLY AGENT_STUB_EXIT AGENT_STUB_CHAT AGENT_STUB_MODELS AGENT_STUB_CHAT_HOLDS
  # The refusal without a key is what this suite covers, so the environment
  # the runner or a developer carries must not supply one.
  unset CURSOR_API_KEY
  STATE="$BATS_TEST_TMPDIR/state"
  WORKSPACE="$BATS_TEST_TMPDIR/workspace"
  mkdir -p "$WORKSPACE"
  @set OPTS "$(agents__new_run_options)" \
    '.provider' cursor-cli \
    '.api_key' 'cli-key' \
    '."cursor-cli".state_dir' "$STATE" \
    '."cursor-cli".workspace' "$WORKSPACE"
}

teardown() {
  release
}

# Lets a stub run that waits on the release file finish.
release() {
  if [ -n "${AGENT_STUB_RELEASE:-}" ]; then
    touch "$AGENT_STUB_RELEASE"
  fi
}

# Reads the run $2 on the agent $1 until its status leaves RUNNING and
# CREATING, and prints the record.
settled() {
  local record
  for _ in $(seq 1 60); do
    record="$(cursor_cli_get_run "$OPTS" "$1" "$2")"
    @get __settled__record_status "$record" '.status'
    case "$__settled__record_status" in
      RUNNING|CREATING) sleep 0.1 ;;
      *) printf '%s\n' "$record"; return 0 ;;
    esac
  done
  printf '%s\n' "$record"
}

# The last command line the stub recorded.
last_command() {
  tail -n 1 "$AGENT_STUB_LOG"
}

@test "@agent.cursor-cli: every contract method is re-homed to cursor_cli_<method> on import" {
  for method in token_env_name run followup get_run list_agents list_runs cancel archive artifacts list_models; do
    command -v "cursor_cli_$method" >/dev/null || fail "cursor_cli_$method is not defined"
  done
}

@test "cursor_cli_token_env_name: names CURSOR_API_KEY" {
  run cursor_cli_token_env_name
  assert_output "CURSOR_API_KEY"
}

@test "cursor_cli_run: creates a chat, starts the CLI headless over it in the workspace, and prints the agent, run and output path" {
  run cursor_cli_run "$OPTS" "Land the queue"
  assert_success
  assert_equal "$(text_at "$output" .agent_id)" "chat-1"
  assert_equal "$(text_at "$output" .run_id)" "run-1"
  assert_equal "$(text_at "$output" .url)" "$STATE/chat-1/run-1/out"
  settled chat-1 run-1 >/dev/null
  assert_equal "$(sed -n 1p "$AGENT_STUB_LOG")" "create-chat"
  assert_equal "$(last_command)" "-p --trust --output-format text --workspace $WORKSPACE --resume chat-1 --force Land the queue"
  assert_equal "$(cat "$AGENT_STUB_LOG.key")" "cli-key"
  assert_equal "$(cat "$STATE/chat-1/run-1/prompt")" "Land the queue"
}

@test "cursor_cli_run: the chat is created with no stdin, so a CLI that reads it to the end sees nothing of the caller's" {
  run cursor_cli_run "$OPTS" "Land the queue" <<< "the caller's stdin"
  assert_success
  assert_equal "$(text_at "$output" .agent_id)" "chat-1"
  assert_equal "$(cat "$AGENT_STUB_LOG.stdin")" ""
  settled chat-1 run-1 >/dev/null
}

@test "cursor_cli_run: a CLI that keeps running after printing the chat id is ended once the id is read, and the run goes on" {
  export AGENT_STUB_CHAT_HOLDS=1
  run cursor_cli_run "$OPTS" "Land the queue"
  assert_success
  assert_equal "$(text_at "$output" .agent_id)" "chat-1"
  chat_pid="$(cat "$AGENT_STUB_LOG.chat_pid")"
  for _ in $(seq 1 30); do
    kill -0 "$chat_pid" 2>/dev/null || break
    sleep 0.1
  done
  run kill -0 "$chat_pid"
  assert_failure
  settled chat-1 run-1 >/dev/null
}

@test "cursor_cli_run: a model reaches the command line, and force off leaves the flag out" {
  @set with_model "$OPTS" '.model' 'composer-2' '."cursor-cli".force' false
  run cursor_cli_run "$with_model" "x"
  assert_success
  settled chat-1 run-1 >/dev/null
  assert_equal "$(last_command)" "-p --trust --output-format text --workspace $WORKSPACE --resume chat-1 --model composer-2 x"
}

@test "cursor_cli_run: the workspace falls back to the repo when it is a directory, else to the working directory" {
  @set opts "$OPTS" '."cursor-cli".workspace' '' '.repo' "$WORKSPACE"
  run cursor_cli_run "$opts" "x"
  assert_success
  settled chat-1 run-1 >/dev/null
  assert_output --partial "chat-1" <<< "$(last_command)"
  assert_equal "$(last_command | sed 's/.*--workspace \([^ ]*\).*/\1/')" "$WORKSPACE"
  @set opts "$OPTS" '."cursor-cli".workspace' '' '.repo' 'https://gitlab.example/ksoft/x'
  AGENT_STUB_CHAT=chat-2 run cursor_cli_run "$opts" "x"
  assert_success
  settled chat-2 run-1 >/dev/null
  assert_equal "$(last_command | sed 's/.*--workspace \([^ ]*\).*/\1/')" "$PWD"
}

@test "cursor_cli_get_run: RUNNING while the process lives, then FINISHED with the output as the result and the reviews it names" {
  export AGENT_STUB_RELEASE="$BATS_TEST_TMPDIR/release"
  export AGENT_STUB_REPLY="Landed https://gitlab.example/ksoft/x/-/merge_requests/41 and https://github.com/o/r/pull/7; https://gitlab.example/ksoft/x/-/merge_requests/41 twice."
  cursor_cli_run "$OPTS" "x" >/dev/null
  sleep 0.2
  run cursor_cli_get_run "$OPTS" chat-1 run-1
  assert_success
  assert_equal "$(text_at "$output" .status)" "RUNNING"
  release
  record="$(settled chat-1 run-1)"
  assert_equal "$(text_at "$record" .status)" "FINISHED"
  assert_equal "$(text_at "$record" .result)" "$AGENT_STUB_REPLY"
  assert_equal "$(json_at "$record" .reviews)" '["https://github.com/o/r/pull/7","https://gitlab.example/ksoft/x/-/merge_requests/41"]'
  assert_equal "$(text_at "$record" .exit_code)" "0"
  assert_equal "$(text_at "$record" .log)" "$STATE/chat-1/run-1/out"
}

@test "cursor_cli_get_run: a non-zero exit is ERROR, the output still the result; an unknown run is refused" {
  export AGENT_STUB_EXIT=3 AGENT_STUB_REPLY="it broke"
  cursor_cli_run "$OPTS" "x" >/dev/null
  record="$(settled chat-1 run-1)"
  assert_equal "$(text_at "$record" .status)" "ERROR"
  assert_equal "$(text_at "$record" .result)" "it broke"
  assert_equal "$(text_at "$record" .exit_code)" "3"
  run cursor_cli_get_run "$OPTS" chat-1 run-9
  assert_failure
  assert_output --partial "no run run-9 on agent chat-1"
}

@test "cursor_cli_cancel: ends the process and the record says CANCELLED, never ERROR" {
  export AGENT_STUB_RELEASE="$BATS_TEST_TMPDIR/release"
  cursor_cli_run "$OPTS" "x" >/dev/null
  sleep 0.2
  run cursor_cli_cancel "$OPTS" chat-1 run-1
  assert_success
  assert_equal "$(text_at "$output" .id)" "run-1"
  record="$(settled chat-1 run-1)"
  assert_equal "$(text_at "$record" .status)" "CANCELLED"
  pid="$(cat "$STATE/chat-1/run-1/pid")"
  sleep 0.2
  assert_equal "$(process__alive "$pid")" false
}

@test "cursor_cli_followup: a further run resumes the same chat and takes the next id" {
  cursor_cli_run "$OPTS" "first" >/dev/null
  settled chat-1 run-1 >/dev/null
  run cursor_cli_followup "$OPTS" chat-1 "second"
  assert_success
  assert_equal "$(text_at "$output" .run_id)" "run-2"
  settled chat-1 run-2 >/dev/null
  assert_equal "$(last_command)" "-p --trust --output-format text --workspace $WORKSPACE --resume chat-1 --force second"
  assert_equal "$(grep -c '^create-chat$' "$AGENT_STUB_LOG")" "1"
}

@test "cursor_cli_list_agents and cursor_cli_list_runs: newest first, with the latest run's status and id" {
  @set with_name "$OPTS" '.name' 'first agent'
  cursor_cli_run "$with_name" "a" >/dev/null
  settled chat-1 run-1 >/dev/null
  cursor_cli_followup "$OPTS" chat-1 "b" >/dev/null
  settled chat-1 run-2 >/dev/null
  sleep 1.1
  @set with_name "$OPTS" '.name' 'second agent'
  AGENT_STUB_CHAT=chat-2 cursor_cli_run "$with_name" "c" >/dev/null
  settled chat-2 run-1 >/dev/null
  run cursor_cli_list_agents "$OPTS"
  assert_success
  assert_equal "$(text_at "$output" '.[0].id')" "chat-2"
  assert_equal "$(text_at "$output" '.[1].id')" "chat-1"
  assert_equal "$(text_at "$output" '.[1].latestRunId')" "run-2"
  assert_equal "$(text_at "$output" '.[1].status')" "FINISHED"
  assert_equal "$(text_at "$output" '.[1].name')" "first agent"
  @set options "$OPTS" '.list_limit' 1
  run cursor_cli_list_agents "$options"
  assert_equal "$(count_at "$output")" "1"
  run cursor_cli_list_runs "$OPTS" chat-1
  assert_success
  assert_equal "$(joined_at "$(plucked "$output" .id)" . " ")" "run-2 run-1"
}

@test "cursor_cli_archive: forgets the agent and its runs; cursor_cli_artifacts lists each run's output and errors" {
  cursor_cli_run "$OPTS" "a" >/dev/null
  settled chat-1 run-1 >/dev/null
  run cursor_cli_artifacts "$OPTS" chat-1
  assert_success
  assert_equal "$(joined_at "$(plucked "$output" .path)" . " ")" "$STATE/chat-1/run-1/out $STATE/chat-1/run-1/err"
  assert_equal "$(text_at "$output" '.[0].size')" "5"
  run cursor_cli_archive "$OPTS" chat-1
  assert_success
  assert_equal "$(text_at "$output" .id)" "chat-1"
  [ ! -e "$STATE/chat-1" ]
  run cursor_cli_list_agents "$OPTS"
  assert_struct "[]"
}

@test "cursor_cli_list_models: the CLI's lines as ids, and an account with none is an empty array" {
  AGENT_STUB_MODELS="$(printf 'composer-2\nsonnet-4')"
  export AGENT_STUB_MODELS
  run cursor_cli_list_models "$OPTS"
  assert_success
  assert_equal "$(plucked "$output" .id)" '["composer-2","sonnet-4"]'
  unset AGENT_STUB_MODELS
  run cursor_cli_list_models "$OPTS"
  assert_struct "[]"
}

@test "cursor_cli_run: a key cursor-cli does not understand is refused before anything runs" {
  @set with_pool "$OPTS" '."cursor-cli".pool' 'gpu'
  run cursor_cli_run "$with_pool" "x"
  assert_failure
  assert_output --partial "options.schema.json"
  assert_equal "$(wc -l < "$AGENT_STUB_LOG" | tr -d ' ')" "0"
}

@test "cursor_cli_run: without a key it refuses, naming the variable, and runs nothing" {
  @set no_api_key "$OPTS" '.api_key' ''
  run cursor_cli_run "$no_api_key" "x"
  assert_failure
  assert_output --partial "CURSOR_API_KEY"
  assert_equal "$(wc -l < "$AGENT_STUB_LOG" | tr -d ' ')" "0"
}

@test "agents facade: cursor-cli is registered on import and dispatches through the dashed id" {
  run agents__adaptor_registered cursor-cli
  assert_output "true"
  run agents__token_env_name "$OPTS"
  assert_output "CURSOR_API_KEY"
  @set no_api_key "$OPTS" '.api_key' ''
  run agents__with_key "$no_api_key"
  assert_failure
  assert_output --partial "CURSOR_API_KEY"
}
