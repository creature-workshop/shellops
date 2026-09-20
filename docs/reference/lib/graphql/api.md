# lib/graphql/api.sh (module)

GraphQL request primitives with error handling and cursor-based pagination.

Built on http_request from http/api.sh. Handles the GraphQL-specific concern
that errors are returned in the response body (HTTP 200) rather than via
status codes.

## Public functions

### `graphql_load`

Reads a .graphql file from lib/graphql/<service>/<operation>.graphql.

Usage: graphql_load "linear" "get-issue"

### `graphql_request`

Executes a GraphQL query and returns the .data portion of the response.

Checks for .errors in the response body — GraphQL returns HTTP 200 even
on query failures, so http_request alone cannot detect them.

Usage:
  graphql_request "$endpoint" "$http_opts" "$query"
  graphql_request "$endpoint" "$http_opts" "$query" "$variables_json"

### `graphql_paginate`

Executes a paginated GraphQL query and returns all nodes concatenated.

The query MUST include a pageInfo { hasNextPage endCursor } selection and
accept a $cursor: String variable. The data_path identifies where the
paginated connection lives within .data (e.g. ".organization.repositories").

Usage:
  graphql_paginate "$endpoint" "$http_opts" "$query" "$variables" "$data_path"

## Private functions

`__graphql_api__has_errors`, `__graphql_api__log_errors`

