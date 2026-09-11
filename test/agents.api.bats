#!/usr/bin/env bats
# Covers the agents facade: the registry's contract check and ids, the three
# selection sources in their order of authority, the refusals when none
# answers, several are declared, or a stranger is named, the defaults the
# manifest's provider block supplies, the key filled from the adaptor's variable,
# and dispatch to the selected adaptor. A fake adaptor with the full
# contract stands in for a provider.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash
  import "$SHELLOPS_DIR/lib/agents/api.sh"
  unset SHELLOPS_AGENTS FAKE_KEY
  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"
  manifest_get() { printf ''; }
  define_fake
}

# The fake adaptor: every contract function records its call and answers
# with a fixed record.
define_fake() {
  fake_token_env_name() { printf 'FAKE_KEY\n'; }
  fake_run() { echo "run $2" >> "$CALLS"; @obj '.agent_id' a1 '.run_id' r1 '.url' 'https://x/a1'; }
  fake_followup() { echo "followup $2 $3" >> "$CALLS"; @obj '.run_id' r2; }
  fake_get_run() { echo "get_run $2 $3" >> "$CALLS"; cat "$BATS_TEST_TMPDIR/run.json"; }
  fake_list_agents() { echo "list_agents" >> "$CALLS"; @arr; }
  fake_list_runs() { echo "list_runs $2" >> "$CALLS"; @arr; }
  fake_cancel() { echo "cancel $2 $3" >> "$CALLS"; @obj '.id' "$3"; }
  fake_archive() { echo "archive $2" >> "$CALLS"; @obj '.id' "$2"; }
  fake_artifacts() { @arr; }
  fake_list_models() { @arr; }
  agents_register_adaptor fake
  printf '{"id":"r1","status":"FINISHED","result":"done","git":{"branches":[{"repoUrl":"x","branch":"b","prUrl":"https://x/-/merge_requests/7"},{"repoUrl":"x","branch":"c"}]}}\n' > "$BATS_TEST_TMPDIR/run.json"
}

# The manifest as the facade reads it: the providers object $1.
declare_providers() {
  DECLARED="$1"
  manifest_get() { case "$1" in agents_providers) printf '%s\n' "$DECLARED" ;; *) printf '' ;; esac; }
}

fake_options() {
  @set "$(agents_new_run_options)" '.provider' fake '.api_key' k
}

@test "agents_register_adaptor: an adaptor missing contract functions is refused, naming them" {
  half_token_env_name() { printf 'X\n'; }
  run agents_register_adaptor half
  assert_failure
  assert_output --partial "missing contract function(s)"
  assert_output --partial "half_run"
}

@test "agents_adaptor_ids: the registered ids, as an array" {
  run agents_adaptor_ids
  assert_success
  assert_output --partial '"fake"'
}

@test "agents_selected: the options' provider wins" {
  SHELLOPS_AGENTS=cursor run agents_selected "$(fake_options)"
  assert_success
  assert_output "fake"
}

@test "agents_selected: the manifest's sole provider answers when the options do not" {
  declare_providers '{"fake":{}}'
  run agents_selected "$(@set "$(agents_new_run_options)" '.provider' '')"
  assert_success
  assert_output "fake"
}

@test "agents_selected: several declared and none named is a refusal naming them" {
  declare_providers '{"fake":{},"cursor":{}}'
  run agents_selected "$(@set "$(agents_new_run_options)" '.provider' '')"
  assert_failure
  assert_output --partial "no provider selected"
  assert_output --partial "declared: cursor, fake"
}

@test "agents_new_run_options: the sole provider and its env block are the defaults; a named provider takes its own block" {
  declare_providers '{"fake":{"env":{"type":"pool","name":"workers"}}}'
  run agents_new_run_options
  assert_success
  assert_equal "$(jq -r .provider <<< "$output")" "fake"
  assert_equal "$(jq -r .env_type <<< "$output")" "pool"
  assert_equal "$(jq -r .env_name <<< "$output")" "workers"
  assert_equal "$(jq -r .model <<< "$output")" ""

  declare_providers '{"fake":{"env":{"type":"pool"}},"cursor":{"env":{"type":"machine","name":"m1"}}}'
  run agents_new_run_options
  assert_equal "$(jq -r .provider <<< "$output")" ""
  assert_equal "$(jq -r .env_type <<< "$output")" "cloud"
  run agents_new_run_options cursor
  assert_equal "$(jq -r .provider <<< "$output")" "cursor"
  assert_equal "$(jq -r .env_type <<< "$output")" "machine"
  assert_equal "$(jq -r .env_name <<< "$output")" "m1"
}

@test "agents_selected: SHELLOPS_AGENTS answers when neither the options nor the manifest do" {
  SHELLOPS_AGENTS=fake run agents_selected "$(@set "$(agents_new_run_options)" '.provider' '')"
  assert_success
  assert_output "fake"
}

@test "agents_selected: no source answering is a failure naming the registered ids" {
  run agents_selected "$(@set "$(agents_new_run_options)" '.provider' '')"
  assert_failure
  assert_output --partial "no provider selected"
  assert_output --partial "registered: fake"
}

@test "agents_selected: a provider nobody registered is refused by name" {
  run agents_selected "$(@set "$(agents_new_run_options)" '.provider' stranger)"
  assert_failure
  assert_output --partial "'stranger' is not registered"
}

@test "agents_with_key: fills the key from the adaptor's variable, and refuses naming it when unset" {
  FAKE_KEY=secret run agents_with_key "$(@set "$(fake_options)" '.api_key' '')"
  assert_success
  assert_equal "$(jq -r .api_key <<< "$output")" "secret"

  run agents_with_key "$(@set "$(fake_options)" '.api_key' '')"
  assert_failure
  assert_output --partial "set FAKE_KEY"
}

@test "agents_run and friends: dispatch to the selected adaptor with the arguments" {
  run agents_run "$(fake_options)" "do it"
  assert_success
  assert_equal "$(jq -r .agent_id <<< "$output")" "a1"
  run agents_followup "$(fake_options)" a1 "more"
  assert_success
  run agents_cancel "$(fake_options)" a1 r1
  assert_success
  run cat "$CALLS"
  assert_line --index 0 "run do it"
  assert_line --index 1 "followup a1 more"
  assert_line --index 2 "cancel a1 r1"
}
