#!/usr/bin/env bash

:<<'DOC'
Linear API client for issue retrieval.
Built on graphql.api.sh for query execution.
DOC

import "$SHELLOPS_DIR/lib/graphql.api.sh"

__linear_api__ENDPOINT="https://api.linear.app/graphql"

# shellcheck disable=SC2016
__linear_api__ISSUE_QUERY='query($id: String!) {
  issue(id: $id) {
    identifier
    title
    description
    priority
    priorityLabel
    state { name }
    labels { nodes { name } }
  }
}'

:<<'DOC'
Creates default Linear options.

Usage: new_linear_options
DOC
function new_linear_options() {
  jq_set '{}' '.token' ""
}

:<<'DOC'
Fetches a Linear issue by its identifier (e.g. "SHSH-48").

Returns a JSON object with: identifier, title, description, priority,
priorityLabel, state, and labels.

Usage: linear_get_issue "$options" "$issue_id"
DOC
function linear_get_issue() {
  local options="$1" issue_id="$2"
  local token variables result

  token="$(jq_get "$options" '.token')"
  if [[ -z "$token" ]]; then
    error "No Linear API token set"
    return 1
  fi

  variables="$(jq_set '{}' '.id' "$issue_id")"
  result="$(
    graphql_request \
      "$__linear_api__ENDPOINT" \
      "$token" \
      "$__linear_api__ISSUE_QUERY" \
      "$variables"
  )" || return 1

  jq_get "$result" '.issue'
}
