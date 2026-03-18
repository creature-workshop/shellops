#!/usr/bin/env bash

:<<'DOC'
HTTP request primitives with retry and status-code classification.

Behavior:
  2xx → succeed, echo response body
  4xx → fail immediately (client error, not retryable)
  5xx → retry with escalating timeouts
  curl error → warn and retry

All functions echo the response body on success and return 1 on failure.
DOC

__http_api__RETRIES=3
__http_api__COOLDOWN_SECS=1
__http_api__TIMEOUT_STEP_SECS=2

:<<'DOC'
Performs an HTTP JSON request with automatic retry on server errors.

Usage:
  http_request "GET"   "$url" "$auth_header"
  http_request "POST"  "$url" "$auth_header" "$json_body"
  http_request "PATCH" "$url" "$auth_header" "$json_body" "application/vnd.github+json"

Parameters:
  method       HTTP method (GET, POST, PATCH, DELETE, etc.)
  url          Full request URL
  auth_header  Authorization header value (e.g. "token abc" or "Bearer abc")
  body         Optional. JSON request body for POST/PATCH/PUT.
  accept       Optional. Accept header value. Defaults to "application/json".
DOC
function http_request() {
  local method="$1" url="$2" auth_header="$3"
  local body="${4:-}" accept="${5:-application/json}"

  local -a curl_args=(-s -w '\n%{http_code}' -X "$method")
  curl_args+=(-H "Accept: $accept")
  curl_args+=(-H "Authorization: $auth_header")

  if [[ -n "$body" ]]; then
    curl_args+=(-H "Content-Type: application/json")
    curl_args+=(--data "$body")
  fi

  __http_api__execute_with_retry "$method" "$url" "${curl_args[@]}"
}

function __http_api__execute_with_retry() {
  local method="$1" url="$2"
  shift 2

  local raw http_code result curl_err

  for (( attempt = 1; attempt <= __http_api__RETRIES; attempt++ )); do
    (( attempt > 1 )) && sleep "$__http_api__COOLDOWN_SECS"

    local timeout=$(( __http_api__TIMEOUT_STEP_SECS * attempt ))
    local max_time=$(( timeout * 4 ))

    curl_err="$(mktemp)"
    raw="$(curl "$@" --connect-timeout "$timeout" --max-time "$max_time" "$url" 2>"$curl_err")" || true
    http_code="$(tail -n1 <<< "$raw")"
    result="$(sed '$d' <<< "$raw")"

    if [[ "$http_code" == 2* ]]; then
      rm -f "$curl_err"
      echo "$result"
      return 0
    fi

    if [[ -s "$curl_err" ]]; then
      warn "Attempt $attempt/$__http_api__RETRIES: $(cat "$curl_err")"
    fi
    rm -f "$curl_err"

    [[ "$http_code" != 5* && -n "$http_code" ]] && break
  done

  error "HTTP $method $url failed (HTTP $http_code)"
  return 1
}
