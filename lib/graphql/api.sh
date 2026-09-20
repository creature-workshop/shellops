#!/bin/sh

:<<'MODULE'
GraphQL request primitives with error handling and cursor-based pagination.

Built on http_request from http/api.sh. Handles the GraphQL-specific concern
that errors are returned in the response body (HTTP 200) rather than via
status codes.
MODULE

import "$SHELLOPS_DIR/lib/http/api.sh"

__graphql_api__QUERIES_DIR="$SHELLOPS_DIR/lib/graphql"
__graphql_api__EMPTY_VARS="$(@obj)"

:<<'PUB_FUN'
Reads a .graphql file from lib/graphql/<service>/<operation>.graphql.

Usage: graphql_load "linear" "get-issue"
PUB_FUN
graphql_load() {
  __graphql_load__filepath="$__graphql_api__QUERIES_DIR/$1/$2.graphql"

  if [ ! -f "$__graphql_load__filepath" ]; then
    error "GraphQL document not found: $__graphql_load__filepath"
    return 1
  fi

  cat "$__graphql_load__filepath"
}

:<<'PUB_FUN'
Executes a GraphQL query and returns the .data portion of the response.

Checks for .errors in the response body — GraphQL returns HTTP 200 even
on query failures, so http_request alone cannot detect them.

Usage:
  graphql_request "$endpoint" "$http_opts" "$query"
  graphql_request "$endpoint" "$http_opts" "$query" "$variables_json"
PUB_FUN
graphql_request() {
  __graphql_request__endpoint="$1"
  __graphql_request__http_opts="$2"
  __graphql_request__query="$3"
  __graphql_request__variables="${4:-$__graphql_api__EMPTY_VARS}"

  __graphql_request__body="$(@obj \
    '.query' "$__graphql_request__query" \
    '.variables' "$__graphql_request__variables"
  )"

  __graphql_request__result="$(
    http_post "$__graphql_request__endpoint" "$__graphql_request__body" "$__graphql_request__http_opts"
  )" || return 1

  if @is_true "$(__graphql_api__has_errors "$__graphql_request__result")"; then
    __graphql_api__log_errors "$__graphql_request__result" "$__graphql_request__endpoint"
    return 1
  fi

  @get "$__graphql_request__result" '.data'
}

:<<'PUB_FUN'
Executes a paginated GraphQL query and returns all nodes concatenated.

The query MUST include a pageInfo { hasNextPage endCursor } selection and
accept a $cursor: String variable. The data_path identifies where the
paginated connection lives within .data (e.g. ".organization.repositories").

Usage:
  graphql_paginate "$endpoint" "$http_opts" "$query" "$variables" "$data_path"
PUB_FUN
graphql_paginate() {
  __graphql_paginate__endpoint="$1"
  __graphql_paginate__http_opts="$2"
  __graphql_paginate__query="$3"
  __graphql_paginate__variables="${4:-$__graphql_api__EMPTY_VARS}"
  __graphql_paginate__data_path="$5"
  __graphql_paginate__all_nodes="$(@arr)"
  __graphql_paginate__cursor="null"

  while true; do
    __graphql_paginate__vars_with_cursor="$(@set "$__graphql_paginate__variables" '.cursor' "$__graphql_paginate__cursor")"

    __graphql_paginate__data="$(
      graphql_request "$__graphql_paginate__endpoint" \
        "$__graphql_paginate__http_opts" \
        "$__graphql_paginate__query" \
        "$__graphql_paginate__vars_with_cursor"
    )" || return 1

    __graphql_paginate__connection="$(@get "$__graphql_paginate__data" "$__graphql_paginate__data_path")"
    __graphql_paginate__nodes="$(@get "$__graphql_paginate__connection" '.nodes' '.edges' "$(@arr)")"
    __graphql_paginate__has_next="$(@get "$__graphql_paginate__connection" '.pageInfo.hasNextPage')"
    __graphql_paginate__end_cursor="$(@get "$__graphql_paginate__connection" '.pageInfo.endCursor')"

    __graphql_paginate__all_nodes="$(@concat "$__graphql_paginate__all_nodes" "$__graphql_paginate__nodes")"

    if [ "$__graphql_paginate__has_next" != "true" ]; then
      break
    fi

    __graphql_paginate__cursor="$__graphql_paginate__end_cursor"
  done

  echo "$__graphql_paginate__all_nodes"
}

__graphql_api__has_errors() {
  __graphql_api__has_errors__errors="$(@get "$1" '.errors' "$(@arr)")"
  @succeeds [ "$(@len "$__graphql_api__has_errors__errors")" -gt 0 ]
}

__graphql_api__log_errors() {
  __graphql_api__log_errors__errors="$(@get "$1" '.errors' "$(@arr)")"
  __graphql_api__log_errors__messages="$(@join "$(@pluck "$__graphql_api__log_errors__errors" '.message')" "; ")"
  error "GraphQL query to $2 failed: $__graphql_api__log_errors__messages"
}
