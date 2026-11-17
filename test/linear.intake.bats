#!/usr/bin/env bats
# lib/linear/intake: the team and its templates by key, the input an intake
# is made from, the create and update Linear is sent, and the drift between
# what Linear holds and what is declared. Each case stubs graphql__request to
# answer a canned document and record the variables it was handed, so what is
# under test is what each function sends and how it reads the answer.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

with_stubbed_linear() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOT
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/linear/intake.sh"
@obj options ".token" "test"
@obj template ".id" "tpl-1" ".name" "Docs feedback"
@arr templates "\$template"
@obj template_nodes ".nodes" "\$templates"
@obj team ".id" "team-1" ".key" "ASK" ".templates" "\$template_nodes"

$1
EOT
}

@test "linear__intake__team: answers the team with the key, with its templates" {
  run with_stubbed_linear '
graphql__request() { @arr __graphql__request__nodes "$team"; @obj __graphql__request__teams ".nodes" "$__graphql__request__nodes"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".teams" "$__graphql__request__teams"; println "$__graphql__request__out"; }

found="$(linear__intake__team ASK "$options")"
@pick named "$found" id key; @to_json __shown "$named"; println "$__shown"
@member nodes "$found" .templates.nodes; @pluck names "$nodes" .name; @to_json __shown "$names"; println "$__shown"
@to_json __sent "$(cat "$BATS_TEST_TMPDIR/variables")"; println "$__sent"
'
  assert_success
  assert_line --index 0 '{"id":"team-1","key":"ASK"}'
  assert_line --index 1 '["Docs feedback"]'
  assert_line --index 2 '{"key":"ASK"}'
}

@test "linear__intake__team: fails naming the key when Linear has no such team" {
  run with_stubbed_linear '
graphql__request() { @arr __graphql__request__nodes; @obj __graphql__request__teams ".nodes" "$__graphql__request__nodes"; @obj __graphql__request__out ".teams" "$__graphql__request__teams"; println "$__graphql__request__out"; }

linear__intake__team NONE "$options"
'
  assert_failure
  assert_output --partial 'no team with the key NONE'
}

@test "linear__intake__template_id: the id of the template with the name, and a failure naming the team and the name when there is none" {
  run with_stubbed_linear '
linear__intake__template_id "$team" "Docs feedback"
linear__intake__template_id "$team" "Bug report" || echo "failed: $?"
'
  assert_success
  assert_line --index 0 'tpl-1'
  assert_output --partial 'the team ASK has no template named Bug report'
  assert_output --partial 'failed: 1'
}

@test "linear__intake__input: the custom address, the team and the reply sync, with the template only when given and replies true unless declared false" {
  run with_stubbed_linear '
@obj declared ".address" "docs@example.com" ".team" "ASK"
@set declined "$declared" ".replies" false
@to_json __shown "$(linear__intake__input "$declared" team-1 "")"; println "$__shown"
@to_json __shown "$(linear__intake__input "$declared" team-1 tpl-1)"; println "$__shown"
@member __member "$(linear__intake__input "$declined" team-1 "")" .repliesEnabled; @to_json __shown "$__member"; println "$__shown"
'
  assert_success
  assert_line --index 0 '{"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true}'
  assert_line --index 1 '{"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true,"templateId":"tpl-1"}'
  assert_line --index 2 'false'
}

@test "linear__intake__create: sends the input as an asks intake and prints the id and the generated address" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__emailintakeaddress ".id" "in-1" ".address" "abc@intake.linear.app"; @obj __graphql__request__emailintakeaddresscreate ".success" true ".emailIntakeAddress" "$__graphql__request__emailintakeaddress"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".emailIntakeAddressCreate" "$__graphql__request__emailintakeaddresscreate"; println "$__graphql__request__out"; }

@obj input ".forwardingEmailAddress" "docs@example.com" ".teamId" "team-1" ".repliesEnabled" true
@to_json __shown "$(linear__intake__create "$input" "$options")"; println "$__shown"
@member __input "$(cat "$BATS_TEST_TMPDIR/variables")" .input; @to_json __sent "$__input"; println "$__sent"
'
  assert_success
  assert_line --index 0 '{"id":"in-1","address":"abc@intake.linear.app"}'
  assert_line --index 1 '{"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true,"type":"asks"}'
}

@test "linear__intake__create: fails when Linear reports no success" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__emailintakeaddresscreate ".success" false; @obj __graphql__request__out ".emailIntakeAddressCreate" "$__graphql__request__emailintakeaddresscreate"; println "$__graphql__request__out"; }

@obj input ".teamId" "team-1"
linear__intake__create "$input" "$options"
'
  assert_failure
}

@test "linear__intake__update: sends the id and the input and prints the id and the address" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__emailintakeaddress ".id" "in-1" ".address" "abc@intake.linear.app"; @obj __graphql__request__emailintakeaddressupdate ".success" true ".emailIntakeAddress" "$__graphql__request__emailintakeaddress"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".emailIntakeAddressUpdate" "$__graphql__request__emailintakeaddressupdate"; println "$__graphql__request__out"; }

@obj input ".teamId" "team-2"
@to_json __shown "$(linear__intake__update in-1 "$input" "$options")"; println "$__shown"
@to_json __sent "$(cat "$BATS_TEST_TMPDIR/variables")"; println "$__sent"
'
  assert_success
  assert_line --index 0 '{"id":"in-1","address":"abc@intake.linear.app"}'
  assert_line --index 1 '{"id":"in-1","input":{"teamId":"team-2"}}'
}

@test "linear__intake__get: answers the intake, and fails naming the id when Linear has none" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__emailintakeaddress ".id" "in-1" ".address" "abc@intake.linear.app"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".emailIntakeAddress" "$__graphql__request__emailintakeaddress"; println "$__graphql__request__out"; }
@to_json __shown "$(linear__intake__get in-1 "$options")"; println "$__shown"
@to_json __sent "$(cat "$BATS_TEST_TMPDIR/variables")"; println "$__sent"
graphql__request() { @obj __graphql__request__out ".emailIntakeAddress" null; println "$__graphql__request__out"; }
linear__intake__get in-9 "$options" || echo "failed: $?"
'
  assert_success
  assert_line --index 0 '{"id":"in-1","address":"abc@intake.linear.app"}'
  assert_line --index 1 '{"id":"in-1"}'
  assert_output --partial 'no intake with the id in-9'
}

@test "linear__intake__drift: false when the intake matches the input, true on each difference and when disabled" {
  run with_stubbed_linear '
@obj team_ref ".id" "team-1"
@obj template_ref ".id" "tpl-1"
@obj existing ".forwardingEmailAddress" "docs@example.com" ".enabled" true ".repliesEnabled" true ".team" "$team_ref" ".template" "$template_ref"
@obj input ".forwardingEmailAddress" "docs@example.com" ".teamId" "team-1" ".repliesEnabled" true ".templateId" "tpl-1"
@set other_address "$input" ".forwardingEmailAddress" "help@example.com"
@set other_team "$input" ".teamId" "team-2"
@set other_template "$input" ".templateId" "tpl-2"
@set no_replies "$input" ".repliesEnabled" false
@set disabled "$existing" ".enabled" false
linear__intake__drift "$existing" "$input"
linear__intake__drift "$existing" "$other_address"
linear__intake__drift "$existing" "$other_team"
linear__intake__drift "$existing" "$other_template"
linear__intake__drift "$existing" "$no_replies"
linear__intake__drift "$disabled" "$input"
'
  assert_success
  assert_line --index 0 'false'
  assert_line --index 1 'true'
  assert_line --index 2 'true'
  assert_line --index 3 'true'
  assert_line --index 4 'true'
  assert_line --index 5 'true'
}

@test "linear__intake__lock_entry: the id and the generated address of an intake, and nothing else it carries" {
  run with_stubbed_linear '
@obj team_ref ".id" "team-1"
@obj intake ".id" "in-1" ".address" "abc@intake.linear.app" ".enabled" true ".team" "$team_ref"
@to_json __shown "$(linear__intake__lock_entry "$intake")"; println "$__shown"
'
  assert_success
  assert_struct '{"id":"in-1","address":"abc@intake.linear.app"}'
}

@test "linear__intake__resolve: the team and the template resolved into the input, the template left out when none is declared, and a failure for a template the team lacks" {
  run with_stubbed_linear '
graphql__request() { @arr __graphql__request__nodes "$team"; @obj __graphql__request__teams ".nodes" "$__graphql__request__nodes"; @obj __graphql__request__out ".teams" "$__graphql__request__teams"; println "$__graphql__request__out"; }
@obj with_template ".address" "docs@example.com" ".team" "ASK" ".template" "Docs feedback"
@obj without_template ".address" "docs@example.com" ".team" "ASK"
@obj unknown_template ".address" "docs@example.com" ".team" "ASK" ".template" "Bug report"
@to_json __shown "$(linear__intake__resolve "$with_template" "$options")"; println "$__shown"
@to_json __shown "$(linear__intake__resolve "$without_template" "$options")"; println "$__shown"
linear__intake__resolve "$unknown_template" "$options" || echo "failed: $?"
'
  assert_success
  assert_line --index 0 '{"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true,"templateId":"tpl-1"}'
  assert_line --index 1 '{"forwardingEmailAddress":"docs@example.com","teamId":"team-1","repliesEnabled":true}'
  assert_output --partial 'has no template named Bug report'
  assert_output --partial 'failed: 1'
}

@test "linear__intake__ready and linear__intake__options: the key from LINEAR_API_KEY, and a refusal naming it when unset" {
  run with_stubbed_linear '
export LINEAR_API_KEY=lin_x
@get __shown "$(linear__intake__options)" .token; println "$__shown"
linear__intake__ready && echo "ready"
env -u LINEAR_API_KEY bash -c "source \"\$SHELLOPS_DIR/.envrc\"; import \"\$SHELLOPS_DIR/lib/linear/intake.sh\"; linear__intake__ready" || echo "failed: $?"
'
  assert_success
  assert_line --index 0 'lin_x'
  assert_line --index 1 'ready'
  assert_output --partial 'LINEAR_API_KEY is not set'
  assert_output --partial 'failed: 1'
}
