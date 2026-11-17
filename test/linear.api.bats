#!/usr/bin/env bats
# Each case runs its script in a child shell, so the expressions inside the
# single-quoted bodies are meant to stay unexpanded here.
#
# shellcheck disable=SC2016

setup() {
  load helpers/json_setup.bash
}

# Each case stubs linear__get_issue, so what is under test is how the batch
# handles its answers rather than the GraphQL call underneath it.
with_stubbed_linear() {
  env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/linear/api.sh"

$1
EOF
}

@test "linear__get_issues: fetches one issue per identifier" {
  run with_stubbed_linear '
linear__get_issue() { @obj __linear__get_issue__out ".identifier" "$1" ".title" "Issue $1"; println "$__linear__get_issue__out"; }

@split ids "OPS-51
OPS-84"
@obj options ".token" "test"
@pluck __plucked "$(linear__get_issues "$ids" "$options")" .identifier; @to_json __shown "$__plucked"; println "$__shown"
'
  assert_success
  assert_struct '["OPS-51","OPS-84"]'
}

@test "linear__get_issues: an identifier Linear will not answer for is left out" {
  run with_stubbed_linear '
linear__get_issue() {
  [ "$1" = "OPS-84" ] && return 1
  @obj issue ".identifier" "$1" ".title" "Issue $1"
  println "$issue"
}

@split ids "OPS-51
OPS-84
OPS-99"
@obj options ".token" "test"
@pluck __plucked "$(linear__get_issues "$ids" "$options")" .identifier; @to_json __shown "$__plucked"; println "$__shown"
'
  assert_success
  assert_output --partial '["OPS-51","OPS-99"]'
}

@test "linear__get_issues: no identifiers means no requests" {
  run with_stubbed_linear '
linear__get_issue() { echo "should not be called" >&2; return 1; }

@arr none
@obj options ".token" "test"
@to_json __shown "$(linear__get_issues "$none" "$options")"; println "$__shown"
'
  assert_success
  assert_struct "[]"
}

# Each case stubs graphql__request to print the variables it was handed, so
# what is under test is what linear__create_issue sends.
@test "linear__create_issue: sends the team, the title and the description, and no project when the options name none" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__issue ".id" "i1"; @obj __graphql__request__issuecreate ".success" true ".issue" "$__graphql__request__issue"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".issueCreate" "$__graphql__request__issuecreate"; println "$__graphql__request__out"; }

@obj options ".token" "test"
linear__create_issue "team-1" "a title" "a description" "$options" > /dev/null
@to_json __shown "$(cat "$BATS_TEST_TMPDIR/variables")"; println "$__shown"
'
  assert_success
  assert_struct '{"teamId":"team-1","title":"a title","description":"a description"}'
}

@test "linear__create_issue: sends the project when the options name one" {
  run with_stubbed_linear '
graphql__request() { @obj __graphql__request__issue ".id" "i1"; @obj __graphql__request__issuecreate ".success" true ".issue" "$__graphql__request__issue"; @dump variables "$4"; println "$variables" > "$BATS_TEST_TMPDIR/variables"; @obj __graphql__request__out ".issueCreate" "$__graphql__request__issuecreate"; println "$__graphql__request__out"; }

@obj options ".token" "test" ".project" "project-9"
linear__create_issue "team-1" "a title" "a description" "$options" > /dev/null
@get __shown "$(cat "$BATS_TEST_TMPDIR/variables")" .projectId; println "$__shown"
'
  assert_success
  assert_output 'project-9'
}

# The case stubs graphql__paginate to print the variables and the path it was
# handed, so what is under test is what linear__list_untriaged_issues asks for.
@test "linear__list_untriaged_issues: asks for the issues of the given teams, one page after another" {
  run with_stubbed_linear '
graphql__paginate() { @obj page ".variables" "$4" ".path" "$5"; println "$page"; }

@obj options ".token" "test"
@arr teams "team-1" "team-2"
linear__list_untriaged_issues "$options" "$teams"
'
  assert_success
  assert_struct '{"variables":{"teamIds":["team-1","team-2"]},"path":".issues"}'
}

@test "linear__team_keys: the key of every team Linear lists, in Linear's order" {
  run with_stubbed_linear '
@obj ops ".key" OPS ".name" Operations
@obj kaitos ".key" KAITOS ".name" "Kaitos Toolchain"
@arr teams "$ops" "$kaitos"
@to_json __shown "$(linear__team_keys "$teams")"; println "$__shown"
'
  assert_success
  assert_struct '["OPS","KAITOS"]'
}
