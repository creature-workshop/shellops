#!/usr/bin/env bats
# Covers `action agents run` over a stubbed facade: the options the flags
# build, the struct it prints and its exit status per terminal status, the
# cancel when the budget runs out, the throttle that refuses a start, the
# hand-back that comments on and requests review for every review the run
# opened (and the two ways it is skipped), and the incident opened
# when the run cannot start and closed when the next one can.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash
  # The source guard (case "$0") keeps main from running when we source it.
  source "$SHELLOPS_DIR/actions/agents/run"
  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  OPTS_SEEN="$BATS_TEST_TMPDIR/options.json"
  PROMPT_FILE="$BATS_TEST_TMPDIR/prompt.md"
  printf 'Sweep the lint.\n' > "$PROMPT_FILE"
  unset FORGE_ADMIN_TOKEN LINEAR_API_KEY
  export STATUS=FINISHED START_FAILS=false POLL_FAILS=false
  export RECORD='{"id":"r1","status":"FINISHED","result":"Swept.","reviews":["https://gitlab.example/ksoft/x/-/merge_requests/41"]}'
  export AGENTS='[]' RUNS='{}'
  manifest__get() { printf ''; }
  stub_facade
}

# The facade and the forge as the action sees them, every write recorded in
# CALLS, one line each: what was called and with what.
stub_facade() {
  agents__with_key() { printf '%s\n' "$1"; }
  agents__selected() { printf 'cursor\n'; }
  agents__run() {
    @get __stub_facade__provider "$1" '.provider'
    echo "run|$__stub_facade__provider|$2" >> "$CALLS"
    printf '%s\n' "$1" > "$OPTS_SEEN"
    if [ "$START_FAILS" = true ]; then return 1; fi
    @obj __stub_facade__out '.agent_id' a1 '.run_id' r1 '.url' 'https://cursor.example/agents/a1'
    println "$__stub_facade__out"
  }
  agents__poll() {
    echo "poll|$2|$3" >> "$CALLS"
    if [ "$POLL_FAILS" = true ]; then return 1; fi
    printf '%s\n' "$STATUS"
  }
  agents__get_run() {
    echo "get_run|$2|$3" >> "$CALLS"
    @get __stub_facade__out "$RUNS" ".\"$3\"" "$RECORD"
    println "$__stub_facade__out"
  }
  agents__cancel() { echo "cancel|$2|$3" >> "$CALLS"; @obj __agents__cancel__out '.id' "$3"; println "$__agents__cancel__out"; }
  agents__list_agents() { printf '%s\n' "$AGENTS"; }
  forge__new_review_options() { @obj __forge__new_review_options__out '.review_number' '' '.reviewer' '' '.token' ''; println "$__forge__new_review_options__out"; }
  forge__create_review_comment() { @get __stub_facade__review_number "$1" '.review_number'; @get __stub_facade__token "$1" '.token'; echo "comment|$__stub_facade__review_number|$__stub_facade__token|$2" >> "$CALLS"; }
  forge__request_review() { @get __stub_facade__review_number "$1" '.review_number'; @get __stub_facade__reviewer "$1" '.reviewer'; echo "review|$__stub_facade__review_number|$__stub_facade__reviewer" >> "$CALLS"; }
  agents__incident_open() { echo "incident_open|$1|$2|$3" >> "$CALLS"; @obj __agents__incident_open__out '.identifier' OPS-1; println "$__agents__incident_open__out"; }
  agents__incident_close() { echo "incident_close|$1|$2" >> "$CALLS"; }
}

calls() { cat "$CALLS"; }

@test "run: a finished run prints the struct with its reviews and reply, and exits 0" {
  run --separate-stderr main --prompt "$PROMPT_FILE" --no-hand-back
  assert_success
  assert_equal "$(text_at "$output" .agent_id)" "a1"
  assert_equal "$(text_at "$output" .run_id)" "r1"
  assert_equal "$(text_at "$output" .status)" "FINISHED"
  assert_equal "$(text_at "$output" .url)" "https://cursor.example/agents/a1"
  assert_equal "$(json_at "$output" .reviews)" '["https://gitlab.example/ksoft/x/-/merge_requests/41"]'
  assert_equal "$(text_at "$output" .result)" "Swept."
  run calls
  assert_line --index 0 "run||Sweep the lint."
  assert_line --index 1 "poll|a1|r1"
}

@test "run: the flags reach the options: provider, repo, ref, model, name, env, open-review, budget" {
  run --separate-stderr main --text "go" --provider cursor --repo https://x/y --ref feat/z --model composer-2 \
    --name janitor --env pool:workers --open-review --budget 90 --no-hand-back
  assert_success
  seen="$(cat "$OPTS_SEEN")"
  assert_equal "$(text_at "$seen" .provider)" "cursor"
  assert_equal "$(text_at "$seen" .repo)" "https://x/y"
  assert_equal "$(text_at "$seen" .ref)" "feat/z"
  assert_equal "$(text_at "$seen" .model)" "composer-2"
  assert_equal "$(text_at "$seen" .name)" "janitor"
  assert_equal "$(json_at "$seen" .cursor.env)" '{"type":"pool","name":"workers"}'
  assert_equal "$(text_at "$seen" .open_review)" "true"
  assert_equal "$(text_at "$seen" .budget_secs)" "90"
}

@test "run: --env with a type alone sets the type and no name, under the provider's block" {
  run --separate-stderr main --text "go" --env machine --no-hand-back
  assert_success
  assert_equal "$(json_at "$(cat "$OPTS_SEEN")" .cursor.env)" '{"type":"machine"}'
}

@test "run: a run that ends ERROR still prints the struct, and exits 1 naming the status" {
  export STATUS=ERROR
  run main --text "go" --no-hand-back
  assert_failure 1
  assert_output --partial '"status": "ERROR"'
  assert_output --partial "run r1 ended ERROR"
}

@test "run: past the budget the run is cancelled and reported CANCELLED, exit 1" {
  export POLL_FAILS=true
  run main --text "go" --no-hand-back
  assert_failure 1
  assert_output --partial '"status": "CANCELLED"'
  run calls
  assert_line --index 2 "cancel|a1|r1"
}

@test "run: no prompt is refused with the usage; a missing prompt file is refused by path" {
  run main --no-hand-back
  assert_failure 1
  assert_output --partial "a prompt is required"
  assert_output --partial "Usage: action agents run"
  run main --prompt "$BATS_TEST_TMPDIR/nope.md"
  assert_failure 1
  assert_output --partial "no prompt file at"
  run calls
  assert_output ""
}

@test "run: --max-running refuses with exit 3 when as many runs are in flight, and starts nothing" {
  export AGENTS='[{"id":"a8","latestRunId":"r8"},{"id":"a9","latestRunId":"r9"},{"id":"a7","latestRunId":null}]'
  export RUNS='{"r8":{"status":"RUNNING"},"r9":{"status":"CREATING"}}'
  run main --text "go" --max-running 2 --no-hand-back
  assert_failure 3
  assert_output --partial "2 run(s) in flight, at the limit of 2"
  run calls
  refute_line --regexp '^run\|'
}

@test "run: --max-running counts only runs still going; finished ones leave room" {
  export AGENTS='[{"id":"a8","latestRunId":"r8"},{"id":"a9","latestRunId":"r9"}]'
  export RUNS='{"r8":{"status":"RUNNING"},"r9":{"status":"FINISHED"}}'
  run --separate-stderr main --text "go" --max-running 2 --no-hand-back
  assert_success
  run calls
  assert_output --partial "run||go"
}

@test "run: the hand-back comments on every review opened and requests the reviewer's review" {
  export FORGE_ADMIN_TOKEN=forge-key
  run --separate-stderr main --text "go" --reviewer jerrod
  assert_success
  run calls
  assert_line --index 3 --partial "comment|41|forge-key|Opened by an automation: run r1 on agent a1"
  assert_output --partial "Swept."
  assert_line --regexp '^review\|41\|jerrod$'
}

@test "run: without a reviewer the hand-back comments and says no review was requested" {
  export FORGE_ADMIN_TOKEN=forge-key
  run main --text "go"
  assert_success
  assert_output --partial "no --reviewer"
  run calls
  refute_output --partial "review|"
  assert_output --partial "comment|41|"
}

@test "run: without FORGE_ADMIN_TOKEN the hand-back is skipped and said so; --no-hand-back skips it silently" {
  run main --text "go" --reviewer jerrod
  assert_success
  assert_output --partial "hand-back skipped, FORGE_ADMIN_TOKEN is not set"
  run calls
  refute_output --partial "comment|"

  export FORGE_ADMIN_TOKEN=forge-key
  run main --text "go" --reviewer jerrod --no-hand-back
  assert_success
  refute_output --partial "hand-back"
  run calls
  refute_output --partial "comment|"
}

@test "run: a run that opened nothing hands nothing back" {
  export FORGE_ADMIN_TOKEN=forge-key
  export RECORD='{"id":"r1","status":"FINISHED","result":"Nothing to do.","reviews":[]}'
  run --separate-stderr main --text "go" --reviewer jerrod
  assert_success
  assert_equal "$(json_at "$output" .reviews)" '[]'
  run calls
  refute_output --partial "comment|"
}

@test "run: a start that fails opens the incident on the team named, exit 1" {
  export START_FAILS=true LINEAR_API_KEY=lin
  run main --text "go" --name janitor --incident-team OPS --no-hand-back
  assert_failure 1
  run calls
  assert_line --index 1 --partial "incident_open|OPS|janitor: cannot run|the provider refused to start a run"
  refute_output --partial "poll|"
}

@test "run: a start that succeeds closes the incident under the title given" {
  export LINEAR_API_KEY=lin
  run --separate-stderr main --text "go" --incident-team OPS --incident-title "Shepherd: cannot run" --no-hand-back
  assert_success
  run calls
  assert_line --index 1 "incident_close|OPS|Shepherd: cannot run"
}

@test "run: --incident-team without LINEAR_API_KEY is refused before anything starts" {
  run main --text "go" --incident-team OPS
  assert_failure 1
  assert_output --partial "needs LINEAR_API_KEY"
  run calls
  assert_output ""
}

@test "run: without an incident team a failed start opens nothing" {
  export START_FAILS=true
  run main --text "go" --no-hand-back
  assert_failure 1
  run calls
  refute_output --partial "incident"
}
