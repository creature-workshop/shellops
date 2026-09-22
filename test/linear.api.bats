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
