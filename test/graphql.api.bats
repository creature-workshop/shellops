#!/usr/bin/env bats
# shellcheck disable=SC2016,SC2030,SC2031
# SC2016: the GraphQL query strings carry literal $variable references (e.g.
# $cursor) that must not be shell-expanded — single quotes are correct.
# SC2030/SC2031: the http_post override and the body log are shared via files,
# not subshell variables, so the subshell-modification warnings are spurious.

setup() {
  load helpers/json_setup.bash

  # GraphQL client + http stub. http_mock.bash must be loaded after
  # graphql/api.sh (which imports http/api.sh) so its http_request overrides
  # the real curl-based one.
  source "$SHELLOPS_DIR/lib/graphql/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  # http_mock logs only method + URL, but graphql_request's correctness lives
  # in the JSON *body* it builds: the variables-default gotcha and the cursor
  # threaded through pagination. Wrap the POST wrapper to tee each request body
  # (compacted to one line) to a file the tests can read back; the mocked
  # http_request still supplies the canned response.
  GRAPHQL_REQUEST_BODIES="$BATS_TEST_TMPDIR/graphql_bodies.jsonl"
  : > "$GRAPHQL_REQUEST_BODIES"
  http_post() {
    jq -c . <<< "${2:-}" >> "$GRAPHQL_REQUEST_BODIES"
    http_request "POST" "$1" "${2:-}" "${3:-}"
  }
}

# The JSON body (compact) of the Nth (1-based) GraphQL POST made this test.
graphql_nth_request_body() {
  sed -n "${1}p" "$GRAPHQL_REQUEST_BODIES"
}

# ==========================================================================
# graphql_request — variables default ({} / empty-vars gotcha)
# ==========================================================================

@test "graphql_request: default variables serialize to an empty {} object" {
  http_mock_enqueue '{"data":{"viewer":{"login":"octocat"}}}'

  run graphql_request "https://api.test/graphql" '{}' 'query { viewer { login } }'
  assert_success

  # No fourth arg: .variables must be a real empty object, carrying the query
  # alongside it.
  local body
  body="$(graphql_nth_request_body 1)"
  assert_equal "$(jq -r '.variables | type' <<< "$body")" "object"
  assert_equal "$(jq -r '.variables | length' <<< "$body")" "0"
  assert_equal "$(jq -r '.query' <<< "$body")" "query { viewer { login } }"
}

@test "graphql_request: explicit '{}' variables stay an empty object (not mangled to {}})" {
  http_mock_enqueue '{"data":{"ok":true}}'

  run graphql_request "https://api.test/graphql" '{}' 'query { ok }' '{}'
  assert_success

  # The broken ${4:-{}} default expands an explicit "{}" to "{}}", which @set
  # then stores as the *string* "{}}". Assert the fourth arg survived as a JSON
  # object instead.
  local body
  body="$(graphql_nth_request_body 1)"
  assert_equal "$(jq -r '.variables | type' <<< "$body")" "object"
  assert_equal "$(jq -r '.variables | length' <<< "$body")" "0"
}

@test "graphql_request: serializes caller-supplied variables into the body" {
  http_mock_enqueue '{"data":{"repository":{"name":"shellops"}}}'

  local vars='{"owner":"kernelle","name":"shellops"}'
  run graphql_request "https://api.test/graphql" '{}' 'query($owner:String!,$name:String!){...}' "$vars"
  assert_success

  local body
  body="$(graphql_nth_request_body 1)"
  assert_equal "$(jq -r '.variables.owner' <<< "$body")" "kernelle"
  assert_equal "$(jq -r '.variables.name' <<< "$body")" "shellops"
}

# ==========================================================================
# graphql_request — response handling
# ==========================================================================

@test "graphql_request: returns the .data portion of a successful response" {
  http_mock_enqueue '{"data":{"viewer":{"login":"octocat"}}}'

  run graphql_request "https://api.test/graphql" '{}' 'query { viewer { login } }'
  assert_success
  assert_equal "$(jq -r '.viewer.login' <<< "$output")" "octocat"

  run http_mock_request_log
  assert_output --partial "POST https://api.test/graphql"
}

@test "graphql_request: fails and logs the messages when the body carries .errors" {
  # GraphQL returns HTTP 200 even on query failure, so errors live in the body.
  http_mock_enqueue '{"data":null,"errors":[{"message":"Field x does not exist"},{"message":"second problem"}]}'

  run graphql_request "https://api.test/graphql" '{}' 'query { x }'
  assert_failure
  assert_output --partial "GraphQL query to https://api.test/graphql failed"
  assert_output --partial "Field x does not exist"
  assert_output --partial "second problem"
}

@test "graphql_request: returns failure when the HTTP POST fails" {
  http_mock_enqueue_fail

  run graphql_request "https://api.test/graphql" '{}' 'query { x }'
  assert_failure
}

# ==========================================================================
# graphql_paginate — cursor-based pagination
# ==========================================================================

@test "graphql_paginate: follows endCursor across pages and concatenates nodes" {
  http_mock_enqueue '{"data":{"search":{"nodes":[{"id":1},{"id":2}],"pageInfo":{"hasNextPage":true,"endCursor":"CURSOR_1"}}}}'
  http_mock_enqueue '{"data":{"search":{"nodes":[{"id":3}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'

  run graphql_paginate "https://api.test/graphql" '{}' 'query($cursor:String){...}' '{}' '.search'
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" "[1,2,3]"

  # First request seeds the cursor as null; the second threads page 1's endCursor.
  assert_equal "$(jq -r '.variables.cursor' <<< "$(graphql_nth_request_body 1)")" "null"
  assert_equal "$(jq -r '.variables.cursor' <<< "$(graphql_nth_request_body 2)")" "CURSOR_1"
}

@test "graphql_paginate: stops after a single page when hasNextPage is false" {
  http_mock_enqueue '{"data":{"search":{"nodes":[{"id":1}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'

  run graphql_paginate "https://api.test/graphql" '{}' 'query { search { nodes { id } } }' '{}' '.search'
  assert_success
  assert_equal "$(jq -c 'map(.id)' <<< "$output")" "[1]"

  # Exactly one POST means pagination did not loop past the last page.
  run http_mock_request_log
  assert_output "POST https://api.test/graphql"
}

@test "graphql_paginate: reads .edges when the connection has no .nodes" {
  http_mock_enqueue '{"data":{"repos":{"edges":[{"node":{"id":7}}],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'

  run graphql_paginate "https://api.test/graphql" '{}' 'query { repos { edges { node { id } } } }' '{}' '.repos'
  assert_success
  assert_equal "$(jq -c '.' <<< "$output")" '[{"node":{"id":7}}]'
}

@test "graphql_paginate: preserves caller variables alongside the injected cursor" {
  http_mock_enqueue '{"data":{"search":{"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}'

  run graphql_paginate "https://api.test/graphql" '{}' 'query($q:String!,$cursor:String){...}' '{"q":"is:open"}' '.search'
  assert_success

  local body
  body="$(graphql_nth_request_body 1)"
  assert_equal "$(jq -r '.variables.q' <<< "$body")" "is:open"
  assert_equal "$(jq -r '.variables.cursor' <<< "$body")" "null"
}

@test "graphql_paginate: aborts when a later page request fails" {
  http_mock_enqueue '{"data":{"search":{"nodes":[{"id":1}],"pageInfo":{"hasNextPage":true,"endCursor":"CURSOR_1"}}}}'
  http_mock_enqueue_fail

  run graphql_paginate "https://api.test/graphql" '{}' 'query($cursor:String){...}' '{}' '.search'
  assert_failure
}

# ==========================================================================
# graphql_load — query document loader
# ==========================================================================

@test "graphql_load: returns the contents of a .graphql document" {
  run graphql_load "linear" "get-issue"
  assert_success
  assert_output "$(cat "$SHELLOPS_DIR/lib/graphql/linear/get-issue.graphql")"
}

@test "graphql_load: fails when the document does not exist" {
  run graphql_load "linear" "no-such-operation"
  assert_failure
  assert_output --partial "GraphQL document not found"
}
