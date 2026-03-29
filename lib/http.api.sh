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
Convenience wrapper for GET requests.

Usage:
  http_get "$url"
  http_get "$url" '{"auth":"Bearer x"}'
DOC
function http_get() {
  local url="$1" options="${2:-{\}}"
  http_request "GET" "$url" "" "$options"
}

:<<'DOC'
Convenience wrapper for POST requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http_post "$url" "$json_body"
  http_post "$url" "$json_body" '{"auth":"Bearer x"}'
DOC
function http_post() {
  local url="$1" body="${2:-}" options="${3:-{\}}"

  local content_type
  content_type="$(jq_get "$options" '.content_type' 'application/json')"
  options="$(jq_set "$options" '.content_type' "$content_type")"

  http_request "POST" "$url" "$body" "$options"
}

:<<'DOC'
Convenience wrapper for PATCH requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http_patch "$url" "$json_body" '{"auth":"token x"}'
DOC
function http_patch() {
  local url="$1" body="${2:-}" options="${3:-{\}}"

  local content_type
  content_type="$(jq_get "$options" '.content_type' 'application/json')"
  options="$(jq_set "$options" '.content_type' "$content_type")"

  http_request "PATCH" "$url" "$body" "$options"
}

:<<'DOC'
Convenience wrapper for DELETE requests.

Usage:
  http_delete "$url" '{"auth":"Bearer x"}'
DOC
function http_delete() {
  local url="$1" options="${2:-{\}}"
  http_request "DELETE" "$url" "" "$options"
}

:<<'DOC'
Uploads a file via POST. Supports two modes via options.upload_mode:

  "form"   (default) — multipart form upload (-F). Field name controlled
           by options.form_field (default "file").
  "binary" — raw body upload (--data-binary). Content-Type set from
           options.content_type (default "application/octet-stream").

Usage:
  http_upload "$url" "$filepath" '{"auth":"Bearer x","upload_mode":"binary"}'
  http_upload "$url" "$filepath" '{"auth":"token x","form_field":"attachment"}'
DOC
function http_upload() {
  local url="$1" filepath="$2" options="${3:-{\}}"

  local auth accept upload_mode
  auth="$(jq_get "$options" '.auth' '')"
  accept="$(jq_get "$options" '.accept' 'application/json')"
  upload_mode="$(jq_get "$options" '.upload_mode' 'form')"

  local -a curl_args=(-s -w '\n%{http_code}' -X POST)
  curl_args+=(-H "Accept: $accept")

  if [[ -n "$auth" ]]; then
    curl_args+=(-H "Authorization: $auth")
  fi

  case "$upload_mode" in
    binary)
      local content_type
      content_type="$(jq_get "$options" '.content_type' 'application/octet-stream')"
      curl_args+=(-H "Content-Type: $content_type")
      curl_args+=(--data-binary "@$filepath")
      ;;
    form)
      local form_field
      form_field="$(jq_get "$options" '.form_field' 'file')"
      curl_args+=(-F "${form_field}=@${filepath}")
      ;;
    *)
      error "http_upload: unknown upload_mode '$upload_mode'"
      return 1
      ;;
  esac

  __http_api__execute_with_retry "POST" "$url" "$options" "${curl_args[@]}"
}

:<<'DOC'
Low-level HTTP request with automatic retry on server errors.

Prefer the method wrappers (http_get, http_post, http_patch, http_delete)
for standard usage. Call http_request directly only for methods that lack
a wrapper (PUT, etc.).

Parameters:
  method   HTTP method (GET, POST, PATCH, DELETE, etc.)
  url      Full request URL
  body     Optional. Request body.
  options  Optional JSON object with any of:
             auth         - Authorization header value (e.g. "token abc", "Bearer abc")
             accept       - Accept header value. Defaults to "application/json".
             content_type - Content-Type header value. Set by http_post/http_patch; omitted if absent.
             max_time     - Fixed curl --max-time in seconds. Overrides escalating default.
             retries      - Number of attempts. Defaults to 3.
DOC
function http_request() {
  local method="$1" url="$2"
  local body="${3:-}" options="${4:-{\}}"

  local auth accept content_type
  auth="$(jq_get "$options" '.auth' '')"
  accept="$(jq_get "$options" '.accept' 'application/json')"
  content_type="$(jq_get "$options" '.content_type' '')"

  local -a curl_args=(-s -w '\n%{http_code}' -X "$method")
  curl_args+=(-H "Accept: $accept")

  if [[ -n "$auth" ]]; then
    curl_args+=(-H "Authorization: $auth")
  fi

  if [[ -n "$content_type" ]]; then
    curl_args+=(-H "Content-Type: $content_type")
  fi

  if [[ -n "$body" ]]; then
    curl_args+=(--data "$body")
  fi

  __http_api__execute_with_retry "$method" "$url" "$options" "${curl_args[@]}"
}

function __http_api__execute_with_retry() {
  local method="$1" url="$2" options="$3"
  shift 3

  local retries max_time_override
  retries="$(jq_get "$options" '.retries' "$__http_api__RETRIES")"
  max_time_override="$(jq_get "$options" '.max_time' '')"

  local raw http_code result curl_err

  for (( attempt = 1; attempt <= retries; attempt++ )); do
    (( attempt > 1 )) && sleep "$__http_api__COOLDOWN_SECS"

    local timeout=$(( __http_api__TIMEOUT_STEP_SECS * attempt ))
    local max_time
    if [[ -n "$max_time_override" ]]; then
      max_time="$max_time_override"
    else
      max_time=$(( timeout * 4 ))
    fi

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
      warn "Attempt $attempt/$retries: $(cat "$curl_err")"
    fi
    rm -f "$curl_err"

    [[ "$http_code" != 5* && -n "$http_code" ]] && break
  done

  error "HTTP $method $url failed (HTTP $http_code)"
  return 1
}
