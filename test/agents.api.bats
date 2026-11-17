#!/usr/bin/env bats
# Covers the agents facade: the registry's contract check and ids, the three
# selection sources in their order of authority, the refusals when none
# answers, several are declared, or a stranger is named, the provider block
# the manifest seeds and a caller writes into, the key filled from the
# adaptor's variable, dispatch to the selected adaptor, and the composites
# over get_run: the poll to a terminal status and its budget, the result,
# the review URLs. A fake adaptor with the full contract stands in for a
# provider.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/api.sh"
  unset SHELLOPS_AGENTS FAKE_KEY
  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  manifest__get() { printf ''; }
  define_fake
}

# The fake adaptor: every contract function records its call and answers
# with a fixed record.
define_fake() {
  fake_token_env_name() { printf 'FAKE_KEY\n'; }
  fake_run() { echo "run $2" >> "$CALLS"; @obj __fake_run__out '.agent_id' a1 '.run_id' r1 '.url' 'https://x/a1'; println "$__fake_run__out"; }
  fake_followup() { echo "followup $2 $3" >> "$CALLS"; @obj __fake_followup__out '.run_id' r2; println "$__fake_followup__out"; }
  fake_get_run() { echo "get_run $2 $3" >> "$CALLS"; cat "$BATS_TEST_TMPDIR/run.json"; }
  fake_list_agents() { echo "list_agents" >> "$CALLS"; @arr __fake_list_agents__out; println "$__fake_list_agents__out"; }
  fake_list_runs() { echo "list_runs $2" >> "$CALLS"; @arr __fake_list_runs__out; println "$__fake_list_runs__out"; }
  fake_cancel() { echo "cancel $2 $3" >> "$CALLS"; @obj __fake_cancel__out '.id' "$3"; println "$__fake_cancel__out"; }
  fake_archive() { echo "archive $2" >> "$CALLS"; @obj __fake_archive__out '.id' "$2"; println "$__fake_archive__out"; }
  fake_artifacts() { @arr __fake_artifacts__out; println "$__fake_artifacts__out"; }
  fake_list_models() { @arr __fake_list_models__out; println "$__fake_list_models__out"; }
  agents__register_adaptor fake
  printf '{"id":"r1","status":"FINISHED","result":"done","reviews":["https://x/-/merge_requests/7"]}\n' > "$BATS_TEST_TMPDIR/run.json"
}

# The manifest as the facade reads it: the providers object $1.
declare_providers() {
  DECLARED="$1"
  manifest__get() { case "$1" in agents_providers) printf '%s\n' "$DECLARED" ;; *) printf '' ;; esac; }
}

fake_options() {
  @set __fake_options__out "$(agents__new_run_options)" '.provider' fake '.api_key' k '.poll_secs' 0 '.budget_secs' "${1:-60}"
  println "$__fake_options__out"
}

@test "agents__register_adaptor: an adaptor missing contract functions is refused, naming them" {
  half_token_env_name() { printf 'X\n'; }
  run agents__register_adaptor half
  assert_failure
  assert_output --partial "missing contract function(s)"
  assert_output --partial "half_run"
}

@test "agents__load_adaptors: scans a directory for the kind, imports each contract and loads it by its stem, once" {
  run agents__load_adaptors "$SHELLOPS_DIR/lib/agents/fixtures"
  assert_success
  agents__load_adaptors "$SHELLOPS_DIR/lib/agents/fixtures"
  assert_equal "$(kinded_token_env_name)" "KINDED_KEY"
  assert_equal "$(agents__adaptor_registered kinded)" true
  assert_equal "$(@println "$(agents__adaptor_ids)" | grep -cxF kinded)" "1"
  run agents__load_adaptors "$BATS_TEST_TMPDIR/nothing-here"
  assert_success
}

@test "agents__register_adaptor: declares the adaptor's key variable as a fingerprinted secret" {
  export FINGERPRINT_OUT="$BATS_TEST_TMPDIR/fingerprint"
  agents__load_adaptors "$SHELLOPS_DIR/lib/agents/fixtures"
  run cat "$FINGERPRINT_OUT"
  assert_output --partial "KINDED_KEY"
}

@test "agents__adaptor_ids: cursor is registered on import, and the fake beside it" {
  run agents__adaptor_ids
  assert_success
  assert_output --partial '"cursor"'
  assert_output --partial '"fake"'
}

@test "agents__selected: the options' provider wins" {
  SHELLOPS_AGENTS=cursor run agents__selected "$(fake_options)"
  assert_success
  assert_output "fake"
}

@test "agents__selected: the manifest's sole provider answers when the options do not" {
  declare_providers '{"fake":{}}'
  @set no_provider "$(agents__new_run_options)" '.provider' ''
  run agents__selected "$no_provider"
  assert_success
  assert_output "fake"
}

@test "agents__selected: several declared and none named is a refusal naming them" {
  declare_providers '{"fake":{},"cursor":{}}'
  @set no_provider "$(agents__new_run_options)" '.provider' ''
  run agents__selected "$no_provider"
  assert_failure
  assert_output --partial "no provider selected"
  assert_output --partial "declared: cursor, fake"
}

@test "agents__new_run_options: the sole provider's manifest block sits under its id; a named provider takes its own; none named carries no block" {
  declare_providers '{"fake":{"env":{"type":"pool","name":"workers"}}}'
  run agents__new_run_options
  assert_success
  assert_equal "$(text_at "$output" .provider)" "fake"
  assert_equal "$(json_at "$output" .fake)" '{"env":{"type":"pool","name":"workers"}}'
  assert_equal "$(text_at "$output" .model)" ""

  declare_providers '{"fake":{"env":{"type":"pool"}},"cursor":{"env":{"type":"machine"}}}'
  run agents__new_run_options
  assert_equal "$(text_at "$output" .provider)" ""
  assert_equal "$(has_member "$output" . fake)" false
  assert_equal "$(has_member "$output" . cursor)" false
  run agents__new_run_options cursor
  assert_equal "$(text_at "$output" .provider)" "cursor"
  assert_equal "$(json_at "$output" .cursor)" '{"env":{"type":"machine"}}'
  assert_equal "$(json_at "$output" .fake)" 'null'
}

@test "agents__set_provider_option: writes under the selected provider's block, and fails as selection does" {
  run agents__set_provider_option "$(fake_options)" '.env.type' pool
  assert_success
  assert_equal "$(text_at "$output" .fake.env.type)" "pool"
  @set no_provider "$(agents__new_run_options)" '.provider' ''
  run agents__set_provider_option "$no_provider" '.env.type' pool
  assert_failure
  assert_output --partial "no provider selected"
}

@test "agents__selected: SHELLOPS_AGENTS answers when neither the options nor the manifest do" {
  @set no_provider "$(agents__new_run_options)" '.provider' ''
  SHELLOPS_AGENTS=fake run agents__selected "$no_provider"
  assert_success
  assert_output "fake"
}

# The ids after "registered: " in the message, sorted one per line: the
# registry lists them in the live backend's order.
registered_ids() {
  printf '%s\n' "$output" | sed -n 's/.*registered: \(.*\))$/\1/p' | tr -d ' ' | tr ',' '\n' | sort
}

@test "agents__selected: no source answering is a failure naming the registered ids" {
  @set no_provider "$(agents__new_run_options)" '.provider' ''
  run agents__selected "$no_provider"
  assert_failure
  assert_output --partial "no provider selected"
  assert_equal "$(registered_ids)" "$(printf '%s\n' claude-cli cursor cursor-cli fake)"
}

@test "agents__selected: a provider nobody registered is refused by name" {
  @set options "$(agents__new_run_options)" '.provider' stranger
  run agents__selected "$options"
  assert_failure
  assert_output --partial "'stranger' is not registered"
}

@test "agents__with_key: fills the key from the adaptor's variable, and refuses naming it when unset" {
  @set no_api_key "$(fake_options)" '.api_key' ''
  FAKE_KEY=secret run agents__with_key "$no_api_key"
  assert_success
  assert_equal "$(text_at "$output" .api_key)" "secret"

  @set no_api_key "$(fake_options)" '.api_key' ''
  run agents__with_key "$no_api_key"
  assert_failure
  assert_output --partial "set FAKE_KEY"
}

@test "agents__run and friends: dispatch to the selected adaptor with the arguments" {
  run agents__run "$(fake_options)" "do it"
  assert_success
  assert_equal "$(text_at "$output" .agent_id)" "a1"
  run agents__followup "$(fake_options)" a1 "more"
  assert_success
  run agents__cancel "$(fake_options)" a1 r1
  assert_success
  run cat "$CALLS"
  assert_line --index 0 "run do it"
  assert_line --index 1 "followup a1 more"
  assert_line --index 2 "cancel a1 r1"
}

@test "agents__poll: reads until a terminal status and prints it" {
  printf '{"status":"RUNNING"}\n' > "$BATS_TEST_TMPDIR/run.json"
  fake_get_run() {
    echo "get_run" >> "$CALLS"
    if [ "$(wc -l < "$CALLS")" -ge 3 ]; then printf '{"status":"FINISHED"}\n'; else printf '{"status":"RUNNING"}\n'; fi
  }
  run agents__poll "$(fake_options)" a1 r1
  assert_success
  assert_output --partial "FINISHED"
  [ "$(wc -l < "$CALLS")" -eq 3 ]
}

@test "agents__poll: past the budget it fails naming the status and the budget" {
  fake_get_run() { printf '{"status":"RUNNING"}\n'; }
  run agents__poll "$(fake_options 0)" a1 r1
  assert_failure
  assert_output --partial "still RUNNING after the budget of 0s"
}

@test "agents__run_is_terminal: the four terminal statuses are, the others are not" {
  for s in FINISHED ERROR CANCELLED EXPIRED; do
    assert_equal "$(agents__run_is_terminal "$s")" true
  done
  assert_equal "$(agents__run_is_terminal RUNNING)" false
  assert_equal "$(agents__run_is_terminal CREATING)" false
}

@test "agents__result: the run's final reply" {
  run agents__result "$(fake_options)" a1 r1
  assert_success
  assert_output "done"
}

@test "agents__review_urls: the reviews the agent opened on the run" {
  run agents__review_urls "$(fake_options)" a1 r1
  assert_success
  assert_equal "$(json_of "$output")" '["https://x/-/merge_requests/7"]'
}

@test "interpreter__load_agent: a dashed id binds its methods with underscores, and the facade finds them" {
  @agent.two-words() {
    @token_env_name() { printf 'TWO_WORDS_KEY\n'; }
    @run() { @obj __run__out '.agent_id' t '.run_id' r '.url' ''; println "$__run__out"; }
    @followup() { @obj __followup__out '.run_id' r2; println "$__followup__out"; }
    @get_run() { @arr reviews; @obj __get_run__out '.status' FINISHED '.result' '' '.reviews' "$reviews"; println "$__get_run__out"; }
    @list_agents() { @arr __list_agents__out; println "$__list_agents__out"; }
    @list_runs() { @arr __list_runs__out; println "$__list_runs__out"; }
    @cancel() { @obj __cancel__out '.id' "$3"; println "$__cancel__out"; }
    @archive() { @obj __archive__out '.id' "$2"; println "$__archive__out"; }
    @artifacts() { @arr __artifacts__out; println "$__artifacts__out"; }
    @list_models() { @arr __list_models__out; println "$__list_models__out"; }
  }
  agents__load_adaptor two-words
  command -v two_words_run >/dev/null || fail "two_words_run is not defined"
  run agents__adaptor_registered two-words
  assert_output "true"
  @set options "$(agents__new_run_options)" '.provider' two-words
  run agents__token_env_name "$options"
  assert_output "TWO_WORDS_KEY"
}
