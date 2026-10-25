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
linear__get_issue() { @obj ".identifier" "$1" ".title" "Issue $1"; }

ids="$(@split "OPS-51
OPS-84")"
linear__get_issues "$ids" "$(@obj ".token" "test")" | jq -c "[.[] | .identifier]"
'
  assert_success
  assert_output '["OPS-51","OPS-84"]'
}

@test "linear__get_issues: an identifier Linear will not answer for is left out" {
  run with_stubbed_linear '
linear__get_issue() {
  [ "$1" = "OPS-84" ] && return 1
  @obj ".identifier" "$1" ".title" "Issue $1"
}

ids="$(@split "OPS-51
OPS-84
OPS-99")"
linear__get_issues "$ids" "$(@obj ".token" "test")" | jq -c "[.[] | .identifier]"
'
  assert_success
  assert_output --partial '["OPS-51","OPS-99"]'
}

@test "linear__get_issues: no identifiers means no requests" {
  run with_stubbed_linear '
linear__get_issue() { echo "should not be called" >&2; return 1; }

linear__get_issues "$(@arr)" "$(@obj ".token" "test")" | jq -c .
'
  assert_success
  assert_output "[]"
}

# Each case stubs graphql__request to print the variables it was handed, so
# what is under test is what linear__create_issue sends.
@test "linear__create_issue: sends the team, the title and the description, and no project when the options name none" {
  run with_stubbed_linear '
graphql__request() { printf "%s" "$4" > "$BATS_TEST_TMPDIR/variables"; @obj ".issueCreate" "$(@obj ".success" true ".issue" "$(@obj ".id" "i1")")"; }

linear__create_issue "team-1" "a title" "a description" "$(@obj ".token" "test")" > /dev/null
jq -c "." "$BATS_TEST_TMPDIR/variables"
'
  assert_success
  assert_output '{"teamId":"team-1","title":"a title","description":"a description"}'
}

@test "linear__create_issue: sends the project when the options name one" {
  run with_stubbed_linear '
graphql__request() { printf "%s" "$4" > "$BATS_TEST_TMPDIR/variables"; @obj ".issueCreate" "$(@obj ".success" true ".issue" "$(@obj ".id" "i1")")"; }

linear__create_issue "team-1" "a title" "a description" "$(@obj ".token" "test" ".project" "project-9")" > /dev/null
jq -r ".projectId" "$BATS_TEST_TMPDIR/variables"
'
  assert_success
  assert_output 'project-9'
}

# The case stubs graphql__paginate to print the variables and the path it was
# handed, so what is under test is what linear__list_untriaged_issues asks for.
@test "linear__list_untriaged_issues: asks for the issues of the given teams, one page after another" {
  run with_stubbed_linear '
graphql__paginate() { @obj ".variables" "$4" ".path" "$5" | jq -c .; }

linear__list_untriaged_issues "$(@obj ".token" "test")" "$(@arr "team-1" "team-2")"
'
  assert_success
  assert_output '{"variables":{"teamIds":["team-1","team-2"]},"path":".issues"}'
}

@test "linear__team_keys: the key of every team Linear lists, in Linear'"'"'s order" {
  run with_stubbed_linear '
ops="$(@obj ".key" OPS ".name" Operations)"
kaitos="$(@obj ".key" KAITOS ".name" "Kaitos Toolchain")"
linear__team_keys "$(@arr "$ops" "$kaitos")" | jq -c .
'
  assert_success
  assert_output '["OPS","KAITOS"]'
}

@test "linear__list_issues: pages through every issue, sending the options' filter as it is" {
  run env SHELLOPS_DIR="$SHELLOPS_DIR" bash -euo pipefail <<EOF
export PROJ="$SHELLOPS_DIR"
source "$SHELLOPS_DIR/.envrc"
import "\$SHELLOPS_DIR/lib/linear/api.sh"
source "$TEST_DIR/helpers/http_mock.bash"
http_mock_reset
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/issues-with-attachment-page-1.json"
http_mock_enqueue_file "$TEST_DIR/fixtures/linear/issues-with-attachment-page-2.json"

names="\$(@obj ".in" "\$(@arr "In Review" Landing)")"
state="\$(@obj ".name" "\$names")"
filter="\$(@obj ".state" "\$state")"
linear__list_issues "\$(@obj ".token" test ".filter" "\$filter")" | jq -c "[.[] | .identifier]"
http_mock_body_log | jq -c ".variables"
EOF
  assert_success
  assert_line --index 0 '["OPS-1","OPS-2","OPS-3","SITE-4","OPS-5","OPS-6"]'
  assert_line --index 1 '{"filter":{"state":{"name":{"in":["In Review","Landing"]}}},"cursor":null}'
  assert_line --index 2 '{"filter":{"state":{"name":{"in":["In Review","Landing"]}}},"cursor":"cursor-page-1"}'
}
