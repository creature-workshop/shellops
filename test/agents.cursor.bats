#!/usr/bin/env bats
# Covers the cursor adaptor against the HTTP mock: the create body a run
# sends (prompt, model, name, repository and ref, environment), the URL and
# method of every other contract call, what each prints from the response
# (the run record with its reviews added), the refusal of an option cursor
# does not understand, the refusal without a key, and the @agent contract
# the adaptor is authored as.
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset
  manifest__get() { printf ''; }
  @set OPTS "$(agents__new_run_options)" '.provider' cursor '.api_key' 'cur-key'
}

created='{"agent":{"id":"bc-1","status":"ACTIVE","url":"https://cursor.com/agents/bc-1"},"run":{"id":"run-1","status":"CREATING"}}'

@test "cursor_run: posts the prompt to /v1/agents and prints the agent, run and url" {
  http_mock_enqueue "$created"
  run cursor_run "$OPTS" "Add a README"
  assert_success
  assert_equal "$(jq -r .agent_id <<< "$output")" "bc-1"
  assert_equal "$(jq -r .run_id <<< "$output")" "run-1"
  assert_equal "$(jq -r .url <<< "$output")" "https://cursor.com/agents/bc-1"
  run http_mock_request_log
  assert_output "POST https://api.cursor.com/v1/agents"
  run http_mock_body_log
  assert_equal "$(jq -c . <<< "$output")" '{"prompt":{"text":"Add a README"},"autoCreatePR":false}'
}

@test "cursor_run: a repository, its ref, a model, a name and a pool all reach the body" {
  http_mock_enqueue "$created"
  @set opts "$OPTS" '.repo' 'https://gitlab.example/ksoft/x' '.ref' 'feat/y' '.model' 'composer-2' '.name' 'janitor' '.cursor.env.type' pool '.cursor.env.name' 'workers' '.open_review' true
  run cursor_run "$opts" "sweep"
  assert_success
  body="$(http_mock_body_log)"
  assert_equal "$(jq -r '.repos[0].url' <<< "$body")" "https://gitlab.example/ksoft/x"
  assert_equal "$(jq -r '.repos[0].startingRef' <<< "$body")" "feat/y"
  assert_equal "$(jq -r '.model.id' <<< "$body")" "composer-2"
  assert_equal "$(jq -r '.name' <<< "$body")" "janitor"
  assert_equal "$(jq -c '.env' <<< "$body")" '{"type":"pool","name":"workers"}'
  assert_equal "$(jq -r '.autoCreatePR' <<< "$body")" "true"
}

@test "cursor_run: a pool with no name sends the type alone; the cloud default sends no env" {
  http_mock_enqueue "$created"
  @set at1 "$OPTS" '.cursor.env.type' pool
  run cursor_run "$at1" "x"
  assert_success
  assert_equal "$(http_mock_body_log | jq -c '.env')" '{"type":"pool"}'
  http_mock_reset
  http_mock_enqueue "$created"
  run cursor_run "$OPTS" "x"
  assert_equal "$(http_mock_body_log | jq -c '.env')" 'null'
}

@test "cursor_run: a key cursor does not understand is refused before anything is sent" {
  @set at2 "$OPTS" '.cursor.pools' 'gpu'
  run cursor_run "$at2" "x"
  assert_failure
  assert_output --partial "options.schema.json"
  assert_output --partial "pools"
  run http_mock_request_log
  assert_output ""
}

@test "cursor_run: without a key it refuses, naming the variable, and sends nothing" {
  @set at3 "$OPTS" '.api_key' ''
  run cursor_run "$at3" "x"
  assert_failure
  assert_output --partial "CURSOR_AGENT_API_KEY"
  run http_mock_request_log
  assert_output ""
}

@test "cursor_followup: posts a run on the agent and prints its id" {
  http_mock_enqueue '{"run":{"id":"run-2","status":"CREATING"}}'
  run cursor_followup "$OPTS" bc-1 "Also add tests"
  assert_success
  assert_equal "$(jq -r .run_id <<< "$output")" "run-2"
  run http_mock_request_log
  assert_output "POST https://api.cursor.com/v1/agents/bc-1/runs"
  assert_equal "$(http_mock_body_log | jq -r '.prompt.text')" "Also add tests"
}

@test "cursor_get_run: reads the run and prints the record with the reviews it opened" {
  http_mock_enqueue '{"id":"run-1","agentId":"bc-1","status":"FINISHED","result":"Added README.md","git":{"branches":[{"branch":"b","prUrl":"https://x/-/merge_requests/7"},{"branch":"c"}]}}'
  run cursor_get_run "$OPTS" bc-1 run-1
  assert_success
  assert_equal "$(jq -r .result <<< "$output")" "Added README.md"
  assert_equal "$(jq -c .reviews <<< "$output")" '["https://x/-/merge_requests/7"]'
  assert_equal "$(jq -r '.git.branches | length' <<< "$output")" "2"
  run http_mock_request_log
  assert_output "GET https://api.cursor.com/v1/agents/bc-1/runs/run-1"
}

@test "cursor_list_agents: asks for live agents up to the limit and prints the items" {
  http_mock_enqueue '{"items":[{"id":"bc-1","status":"ACTIVE"},{"id":"bc-2","status":"ACTIVE"}]}'
  @set at4 "$OPTS" '.list_limit' 5
  run cursor_list_agents "$at4"
  assert_success
  assert_equal "$(jq length <<< "$output")" 2
  run http_mock_request_log
  assert_output "GET https://api.cursor.com/v1/agents?limit=5&includeArchived=false"
}

@test "cursor_list_runs: the agent's runs" {
  http_mock_enqueue '{"items":[{"id":"run-1"}]}'
  run cursor_list_runs "$OPTS" bc-1
  assert_success
  assert_equal "$(jq -r '.[0].id' <<< "$output")" "run-1"
  run http_mock_request_log
  assert_output "GET https://api.cursor.com/v1/agents/bc-1/runs"
}

@test "cursor_cancel and cursor_archive: post to the run's cancel and the agent's archive" {
  http_mock_enqueue '{"id":"run-1"}'
  http_mock_enqueue '{"id":"bc-1"}'
  run cursor_cancel "$OPTS" bc-1 run-1
  assert_success
  run cursor_archive "$OPTS" bc-1
  assert_success
  run http_mock_request_log
  assert_line --index 0 "POST https://api.cursor.com/v1/agents/bc-1/runs/run-1/cancel"
  assert_line --index 1 "POST https://api.cursor.com/v1/agents/bc-1/archive"
}

@test "cursor_artifacts and cursor_list_models: print the items" {
  http_mock_enqueue '{"items":[{"path":"report.pdf","sizeBytes":10,"updatedAt":"t"}]}'
  http_mock_enqueue '{"items":[{"id":"composer-2"}]}'
  run cursor_artifacts "$OPTS" bc-1
  assert_success
  assert_equal "$(jq -r '.[0].path' <<< "$output")" "report.pdf"
  run cursor_list_models "$OPTS"
  assert_success
  assert_equal "$(jq -r '.[0].id' <<< "$output")" "composer-2"
  run http_mock_request_log
  assert_line --index 0 "GET https://api.cursor.com/v1/agents/bc-1/artifacts"
  assert_line --index 1 "GET https://api.cursor.com/v1/models"
}

@test "@agent.cursor: every contract role is re-homed to cursor_<role> on import" {
  for role in token_env_name run followup get_run list_agents list_runs cancel archive artifacts list_models; do
    command -v "cursor_$role" >/dev/null || fail "cursor_$role is not defined"
  done
}

@test "interpreter__load_agent: a contract missing roles is refused naming them" {
  @agent.half() { @run() { :; }; @cancel() { :; }; }
  run interpreter__load_agent half @agent.half
  assert_failure
  assert_output --partial "agent half missing required role(s)"
  assert_output --partial "token_env_name"
  assert_output --partial "list_models"
  refute_output --partial " run "
}

@test "cursor_token_env_name: names CURSOR_AGENT_API_KEY" {
  run cursor_token_env_name
  assert_output "CURSOR_AGENT_API_KEY"
}
