#!/usr/bin/env bats
# Covers `action agents run` over a stubbed facade: the options the flags
# build, the struct it prints and its exit status per terminal status, the
# cancel when the budget runs out, and the throttle that refuses a start.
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
  export STATUS=FINISHED START_FAILS=false POLL_FAILS=false
  export RECORD='{"id":"r1","status":"FINISHED","result":"Swept.","reviews":["https://gitlab.example/ksoft/x/-/merge_requests/41"]}'
  export AGENTS='[]' RUNS='{}'
  manifest_get() { printf ''; }
  stub_facade
}

# The facade as the action sees it, every write recorded in CALLS, one line
# each: what was called and with what.
stub_facade() {
  agents_with_key() { printf '%s\n' "$1"; }
  agents_selected() { printf 'cursor\n'; }
  agents_run() {
    echo "run|$(@get "$1" '.provider')|$2" >> "$CALLS"
    printf '%s\n' "$1" > "$OPTS_SEEN"
    if [ "$START_FAILS" = true ]; then return 1; fi
    @obj '.agent_id' a1 '.run_id' r1 '.url' 'https://cursor.example/agents/a1'
  }
  agents_poll() {
    echo "poll|$2|$3" >> "$CALLS"
    if [ "$POLL_FAILS" = true ]; then return 1; fi
    printf '%s\n' "$STATUS"
  }
  agents_get_run() {
    echo "get_run|$2|$3" >> "$CALLS"
    @get "$RUNS" ".\"$3\"" "$RECORD"
  }
  agents_cancel() { echo "cancel|$2|$3" >> "$CALLS"; @obj '.id' "$3"; }
  agents_list_agents() { printf '%s\n' "$AGENTS"; }
}

calls() { cat "$CALLS"; }

@test "run: a finished run prints the struct with its reviews and reply, and exits 0" {
  run --separate-stderr main --prompt "$PROMPT_FILE"
  assert_success
  assert_equal "$(jq -r .agent_id <<< "$output")" "a1"
  assert_equal "$(jq -r .run_id <<< "$output")" "r1"
  assert_equal "$(jq -r .status <<< "$output")" "FINISHED"
  assert_equal "$(jq -r .url <<< "$output")" "https://cursor.example/agents/a1"
  assert_equal "$(jq -c .reviews <<< "$output")" '["https://gitlab.example/ksoft/x/-/merge_requests/41"]'
  assert_equal "$(jq -r .result <<< "$output")" "Swept."
  run calls
  assert_line --index 0 "run||Sweep the lint."
  assert_line --index 1 "poll|a1|r1"
}

@test "run: the flags reach the options: provider, repo, ref, model, name, env, open-review, budget" {
  run --separate-stderr main --text "go" --provider cursor --repo https://x/y --ref feat/z --model composer-2 \
    --name janitor --env pool:workers --open-review --budget 90
  assert_success
  seen="$(cat "$OPTS_SEEN")"
  assert_equal "$(jq -r .provider <<< "$seen")" "cursor"
  assert_equal "$(jq -r .repo <<< "$seen")" "https://x/y"
  assert_equal "$(jq -r .ref <<< "$seen")" "feat/z"
  assert_equal "$(jq -r .model <<< "$seen")" "composer-2"
  assert_equal "$(jq -r .name <<< "$seen")" "janitor"
  assert_equal "$(jq -c .cursor.env <<< "$seen")" '{"type":"pool","name":"workers"}'
  assert_equal "$(jq -r .open_review <<< "$seen")" "true"
  assert_equal "$(jq -r .budget_secs <<< "$seen")" "90"
}

@test "run: --env with a type alone sets the type and no name, under the provider's block" {
  run --separate-stderr main --text "go" --env machine
  assert_success
  assert_equal "$(jq -c .cursor.env < "$OPTS_SEEN")" '{"type":"machine"}'
}

@test "run: a run that ends ERROR still prints the struct, and exits 1 naming the status" {
  export STATUS=ERROR
  run main --text "go"
  assert_failure 1
  assert_output --partial '"status": "ERROR"'
  assert_output --partial "run r1 ended ERROR"
}

@test "run: past the budget the run is cancelled and reported CANCELLED, exit 1" {
  export POLL_FAILS=true
  run main --text "go"
  assert_failure 1
  assert_output --partial '"status": "CANCELLED"'
  run calls
  assert_line --index 2 "cancel|a1|r1"
}

@test "run: no prompt is refused with the usage; a missing prompt file is refused by path" {
  run main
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
  run main --text "go" --max-running 2
  assert_failure 3
  assert_output --partial "2 run(s) in flight, at the limit of 2"
  run calls
  refute_line --regexp '^run\|'
}

@test "run: --max-running counts only runs still going; finished ones leave room" {
  export AGENTS='[{"id":"a8","latestRunId":"r8"},{"id":"a9","latestRunId":"r9"}]'
  export RUNS='{"r8":{"status":"RUNNING"},"r9":{"status":"FINISHED"}}'
  run --separate-stderr main --text "go" --max-running 2
  assert_success
  run calls
  assert_output --partial "run||go"
}
