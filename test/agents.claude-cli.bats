#!/usr/bin/env bats
# Covers the claude-cli adaptor against a stub CLI on the PATH: the session a
# run opens and the headless command line it starts (permission mode, bare,
# MCP config, allowed tools, model, effort, budget, session id, prompt, key),
# the workspace the CLI is started in, the record read back while the process
# runs and once it ends, the reviews parsed out of its output, the cancel that
# ends the process group, the followup that resumes the same session, the
# listings newest first, the archive, the artifacts, the models Anthropic lists
# for the account, the refusal of an option claude-cli does not understand, the
# refusal without a key, and the @agent contract the adaptor is authored as.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  import \
    "$SHELLOPS_DIR/lib/agents/api.sh" \
    "$SHELLOPS_DIR/lib/process/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
  manifest__get() { printf ''; }
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  cp "$TEST_DIR/fixtures/agents/claude.stub.sh" "$STUBS/claude"
  export PATH="$STUBS:$PATH"
  export CLAUDE_STUB_LOG="$BATS_TEST_TMPDIR/claude.log"
  : > "$CLAUDE_STUB_LOG"
  unset CLAUDE_STUB_RELEASE CLAUDE_STUB_REPLY CLAUDE_STUB_EXIT
  # The refusal without a key is what this suite covers, so the environment
  # the runner or a developer carries must not supply one.
  unset ANTHROPIC_API_KEY
  STATE="$BATS_TEST_TMPDIR/state"
  WORKSPACE="$BATS_TEST_TMPDIR/workspace"
  mkdir -p "$WORKSPACE"
  @set OPTS "$(agents__new_run_options)" \
    '.provider' claude-cli \
    '.api_key' 'cli-key' \
    '."claude-cli".state_dir' "$STATE" \
    '."claude-cli".workspace' "$WORKSPACE"
}

teardown() {
  release
}

# Lets a stub run that waits on the release file finish.
release() {
  if [ -n "${CLAUDE_STUB_RELEASE:-}" ]; then
    touch "$CLAUDE_STUB_RELEASE"
  fi
}

# Reads the run $2 on the agent $1 until its status leaves RUNNING and
# CREATING, and prints the record.
settled() {
  local record
  for _ in $(seq 1 60); do
    record="$(claude_cli_get_run "$OPTS" "$1" "$2")"
    @get __settled__get_1 "$record" '.status'
    case "$__settled__get_1" in
      RUNNING|CREATING) sleep 0.1 ;;
      *) printf '%s\n' "$record"; return 0 ;;
    esac
  done
  printf '%s\n' "$record"
}

# The last command line the stub recorded.
last_command() {
  tail -n 1 "$CLAUDE_STUB_LOG"
}

# Starts a run on the options $1 with the prompt $2, waits for it, and prints
# the agent id it was given.
started() {
  local agent
  @get agent "$(claude_cli_run "$1" "$2")" '.agent_id'
  settled "$agent" run-1 >/dev/null
  printf '%s\n' "$agent"
}

@test "@agent.claude-cli: every contract role is re-homed to claude_cli_<role> on import" {
  for role in token_env_name run followup get_run list_agents list_runs cancel archive artifacts list_models; do
    command -v "claude_cli_$role" >/dev/null || fail "claude_cli_$role is not defined"
  done
}

@test "claude_cli_token_env_name: names ANTHROPIC_API_KEY" {
  run claude_cli_token_env_name
  assert_output "ANTHROPIC_API_KEY"
}

@test "claude_cli_run: opens a session, starts the CLI headless in the workspace, and prints the agent, run and output path" {
  run claude_cli_run "$OPTS" "Land the queue"
  assert_success
  agent="$(jq -r .agent_id <<< "$output")"
  assert_equal "$(jq -r .run_id <<< "$output")" "run-1"
  assert_equal "$(jq -r .url <<< "$output")" "$STATE/$agent/run-1/out"
  settled "$agent" run-1 >/dev/null
  assert_equal "$(last_command)" "-p --output-format text --permission-mode bypassPermissions --bare --session-id $agent Land the queue"
  assert_equal "$(cat "$CLAUDE_STUB_LOG.key")" "cli-key"
  assert_equal "$(cat "$CLAUDE_STUB_LOG.cwd")" "$WORKSPACE"
  assert_equal "$(cat "$STATE/$agent/run-1/prompt")" "Land the queue"
  assert_equal "$(wc -l < "$CLAUDE_STUB_LOG" | tr -d ' ')" "1"
}

@test "claude_cli_run: the MCP config, bare off, the allowed tools, the model, the effort and the budget reach the command line" {
  @arr at2 Bash 'Edit(src/**)'
  @set opts "$OPTS" \
    '."claude-cli".mcp_config' '/etc/mcp.json' \
    '."claude-cli".bare' false \
    '."claude-cli".allowed_tools' "$at2" \
    '."claude-cli".effort' high \
    '."claude-cli".max_budget_usd' 5 \
    '.model' 'opus'
  agent="$(started "$opts" "x")"
  assert_equal "$(last_command)" "-p --output-format text --permission-mode bypassPermissions --strict-mcp-config --mcp-config /etc/mcp.json --allowedTools Bash Edit(src/**) --model opus --effort high --max-budget-usd 5 --session-id $agent x"
}

@test "claude_cli_run: the allowed tools go over as one argument, however many there are" {
  @arr at3 Bash Read
  @set opts "$OPTS" '."claude-cli".allowed_tools' "$at3"
  started "$opts" "x" >/dev/null
  assert_equal "$(grep -A1 -x -- '--allowedTools' "$CLAUDE_STUB_LOG.argv" | tail -n 1)" "Bash Read"
}

@test "claude_cli_run: the permission mode the options name reaches the command line" {
  @set opts "$OPTS" '."claude-cli".permission_mode' 'plan'
  agent="$(started "$opts" "x")"
  assert_equal "$(last_command)" "-p --output-format text --permission-mode plan --bare --session-id $agent x"
}

@test "claude_cli_run: the workspace falls back to the repo when it is a directory, else to the working directory" {
  @set opts "$OPTS" '."claude-cli".workspace' '' '.repo' "$WORKSPACE"
  started "$opts" "x" >/dev/null
  assert_equal "$(cat "$CLAUDE_STUB_LOG.cwd")" "$WORKSPACE"
  @set opts "$OPTS" '."claude-cli".workspace' '' '.repo' 'https://gitlab.example/o/r'
  started "$opts" "x" >/dev/null
  assert_equal "$(cat "$CLAUDE_STUB_LOG.cwd")" "$PWD"
}

@test "claude_cli_get_run: RUNNING while the process lives, then FINISHED with the output as the result and the reviews it names" {
  export CLAUDE_STUB_RELEASE="$BATS_TEST_TMPDIR/release"
  export CLAUDE_STUB_REPLY="Landed https://gitlab.example/o/r/-/merge_requests/41 and https://github.com/o/r/pull/7; https://gitlab.example/o/r/-/merge_requests/41 twice."
  @get agent "$(claude_cli_run "$OPTS" "x")" '.agent_id'
  sleep 0.2
  run claude_cli_get_run "$OPTS" "$agent" run-1
  assert_success
  assert_equal "$(jq -r .status <<< "$output")" "RUNNING"
  release
  record="$(settled "$agent" run-1)"
  assert_equal "$(jq -r .status <<< "$record")" "FINISHED"
  assert_equal "$(jq -r .result <<< "$record")" "$CLAUDE_STUB_REPLY"
  assert_equal "$(jq -c .reviews <<< "$record")" '["https://github.com/o/r/pull/7","https://gitlab.example/o/r/-/merge_requests/41"]'
  assert_equal "$(jq -r .exit_code <<< "$record")" "0"
  assert_equal "$(jq -r .log <<< "$record")" "$STATE/$agent/run-1/out"
}

@test "claude_cli_get_run: a non-zero exit is ERROR, the output still the result; an unknown run is refused" {
  export CLAUDE_STUB_EXIT=3 CLAUDE_STUB_REPLY="it broke"
  @get agent "$(claude_cli_run "$OPTS" "x")" '.agent_id'
  record="$(settled "$agent" run-1)"
  assert_equal "$(jq -r .status <<< "$record")" "ERROR"
  assert_equal "$(jq -r .result <<< "$record")" "it broke"
  assert_equal "$(jq -r .exit_code <<< "$record")" "3"
  run claude_cli_get_run "$OPTS" "$agent" run-9
  assert_failure
  assert_output --partial "no run run-9 on agent $agent"
}

@test "claude_cli_cancel: ends the process and the record says CANCELLED, never ERROR" {
  export CLAUDE_STUB_RELEASE="$BATS_TEST_TMPDIR/release"
  @get agent "$(claude_cli_run "$OPTS" "x")" '.agent_id'
  sleep 0.2
  run claude_cli_cancel "$OPTS" "$agent" run-1
  assert_success
  assert_equal "$(jq -r .id <<< "$output")" "run-1"
  record="$(settled "$agent" run-1)"
  assert_equal "$(jq -r .status <<< "$record")" "CANCELLED"
  pid="$(cat "$STATE/$agent/run-1/pid")"
  sleep 0.2
  assert_equal "$(process__alive "$pid")" false
}

@test "claude_cli_followup: a further run resumes the same session by its id and opens no new one" {
  agent="$(started "$OPTS" "first")"
  run claude_cli_followup "$OPTS" "$agent" "second"
  assert_success
  assert_equal "$(jq -r .run_id <<< "$output")" "run-2"
  settled "$agent" run-2 >/dev/null
  assert_equal "$(last_command)" "-p --output-format text --permission-mode bypassPermissions --bare --resume $agent second"
  assert_equal "$(grep -c -- '--session-id' "$CLAUDE_STUB_LOG")" "1"
}

@test "claude_cli_list_agents and claude_cli_list_runs: newest first, with the latest run's status and id" {
  @set at4 "$OPTS" '.name' 'first agent'
  first="$(started "$at4" "a")"
  claude_cli_followup "$OPTS" "$first" "b" >/dev/null
  settled "$first" run-2 >/dev/null
  sleep 1.1
  @set at5 "$OPTS" '.name' 'second agent'
  second="$(started "$at5" "c")"
  run claude_cli_list_agents "$OPTS"
  assert_success
  assert_equal "$(jq -r '.[0].id' <<< "$output")" "$second"
  assert_equal "$(jq -r '.[1].id' <<< "$output")" "$first"
  assert_equal "$(jq -r '.[1].latestRunId' <<< "$output")" "run-2"
  assert_equal "$(jq -r '.[1].status' <<< "$output")" "FINISHED"
  assert_equal "$(jq -r '.[1].name' <<< "$output")" "first agent"
  @set at6 "$OPTS" '.list_limit' 1
  run claude_cli_list_agents "$at6"
  assert_equal "$(jq 'length' <<< "$output")" "1"
  run claude_cli_list_runs "$OPTS" "$first"
  assert_success
  assert_equal "$(jq -r 'map(.id) | join(" ")' <<< "$output")" "run-2 run-1"
}

@test "claude_cli_archive: forgets the agent and its runs; claude_cli_artifacts lists each run's output and errors" {
  agent="$(started "$OPTS" "a")"
  run claude_cli_artifacts "$OPTS" "$agent"
  assert_success
  assert_equal "$(jq -r 'map(.path) | join(" ")' <<< "$output")" "$STATE/$agent/run-1/out $STATE/$agent/run-1/err"
  assert_equal "$(jq -r '.[0].size' <<< "$output")" "5"
  run claude_cli_archive "$OPTS" "$agent"
  assert_success
  assert_equal "$(jq -r .id <<< "$output")" "$agent"
  [ ! -e "$STATE/$agent" ]
  run claude_cli_list_agents "$OPTS"
  assert_struct "[]"
}

@test "claude_cli_list_models: the ids Anthropic lists for the account, in the order it lists them" {
  http_mock_enqueue '{"data":[{"id":"claude-opus-4-5"},{"id":"claude-sonnet-4-5"}],"has_more":false}'
  run claude_cli_list_models "$OPTS"
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" '["claude-opus-4-5","claude-sonnet-4-5"]'
  run http_mock_request_log
  assert_output "GET https://api.anthropic.com/v1/models"
  assert_equal "$(wc -l < "$CLAUDE_STUB_LOG" | tr -d ' ')" "0"
}

@test "claude_cli_list_models: an account that lists none gives an empty array" {
  http_mock_enqueue '{"data":[],"has_more":false}'
  run claude_cli_list_models "$OPTS"
  assert_success
  assert_struct "[]"
}

@test "claude_cli_list_models: without a key it refuses, naming the variable, and asks nobody" {
  @set at7 "$OPTS" '.api_key' ''
  run claude_cli_list_models "$at7"
  assert_failure
  assert_output --partial "ANTHROPIC_API_KEY"
  assert_equal "$(http_mock_request_log | wc -l | tr -d ' ')" "0"
}

@test "claude_cli_run: a key claude-cli does not understand is refused before anything runs" {
  @set at8 "$OPTS" '."claude-cli".pool' 'gpu'
  run claude_cli_run "$at8" "x"
  assert_failure
  assert_output --partial "options.schema.json"
  assert_equal "$(wc -l < "$CLAUDE_STUB_LOG" | tr -d ' ')" "0"
}

@test "claude_cli_run: without a key it refuses, naming the variable, and runs nothing" {
  @set at9 "$OPTS" '.api_key' ''
  run claude_cli_run "$at9" "x"
  assert_failure
  assert_output --partial "ANTHROPIC_API_KEY"
  assert_equal "$(wc -l < "$CLAUDE_STUB_LOG" | tr -d ' ')" "0"
}

@test "agents facade: claude-cli is registered on import and dispatches through the dashed id" {
  run agents__adaptor_registered claude-cli
  assert_output "true"
  run agents__token_env_name "$OPTS"
  assert_output "ANTHROPIC_API_KEY"
  @set at10 "$OPTS" '.api_key' ''
  run agents__with_key "$at10"
  assert_failure
  assert_output --partial "ANTHROPIC_API_KEY"
}
