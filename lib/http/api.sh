#!/bin/sh

:<<'MODULE'
HTTP request primitives with retry and status-code classification.

Behavior:
  2xx → succeed, echo response body
  4xx → fail immediately (client error, not retryable)
  5xx → retry with escalating timeouts
  curl error → warn and retry

All functions echo the response body on success and return 1 on failure.
MODULE

: <<'CONST'
Structs and the log verbs arrive from .envrc, which sources them before any
library; this file names no import so a test may source it on its own.
CONST
__http_api__DIR="$SHELLOPS_DIR/lib/http"

__http_api__RETRIES=3
__http_api__COOLDOWN_SECS=1
__http_api__TIMEOUT_STEP_SECS=2
__http_api__LAST_HTTP_CODE=""
__http_api__LAST_CURL_ERR=""
__http_api__LAST_BODY=""

__http_api__reset_failure_detail() {
  __http_api__LAST_HTTP_CODE=""
  __http_api__LAST_CURL_ERR=""
  __http_api__LAST_BODY=""
}

:<<'PUB_FUN'
Prints the response body of the last request that failed on a non-2xx status,
for a caller that reads the server's own error out of it. The request must
have run in the caller's shell: a request inside command substitution keeps
its failure detail in that subshell, so redirect its output to a file instead.

Usage:
  if ! http_post "$url" "$body" "$opts" > "$tmp"; then
    error "token request refused: $(@get "$(http_last_body)" '.error_description' '')"
  fi
PUB_FUN
http_last_body() {
  printf '%s\n' "${__http_api__LAST_BODY:-}"
}

:<<'PUB_FUN'
Prints the status code of the last request that failed on a non-2xx status,
empty when curl got no status at all, for a caller deciding whether the
failure is worth another try. It lives in the caller's shell the way
http_last_body does, so the request must have run there.
PUB_FUN
http_last_status() {
  printf '%s\n' "${__http_api__LAST_HTTP_CODE:-}"
}

__http_api__format_failure_detail() {
  __http_api__format_failure_detail__detail=""

  if [ -n "${__http_api__LAST_HTTP_CODE:-}" ]; then
    __http_api__format_failure_detail__detail="last status ${__http_api__LAST_HTTP_CODE}"
  fi

  if [ -n "${__http_api__LAST_CURL_ERR:-}" ]; then
    if [ -n "$__http_api__format_failure_detail__detail" ]; then
      __http_api__format_failure_detail__detail="${__http_api__format_failure_detail__detail}; curl: ${__http_api__LAST_CURL_ERR}"
    else
      __http_api__format_failure_detail__detail="curl: ${__http_api__LAST_CURL_ERR}"
    fi
  fi

  if [ -n "$__http_api__format_failure_detail__detail" ]; then
    printf ' (%s)' "$__http_api__format_failure_detail__detail"
  fi
}

:<<'PUB_FUN'
Prints query $1, an object of parameters, as the query string a URL
carries: every value percent-encoded, the pairs joined with &.

  http_query_string "$(@obj '.q' "name = 'a'" '.fields' 'id,name')"
    -> q=name%20%3D%20%27a%27&fields=id%2Cname
PUB_FUN
http_query_string() {
  @jq "$__http_api__DIR/query_string.jq" "$1" -r -L "$__http_api__DIR"
}

:<<'PUB_FUN'
Prints string $1 percent-encoded as one URL component, fit to stand as a
path segment or a parameter value.

  http_encode "'Over cap'!A1:Y"  ->  %27Over%20cap%27%21A1%3AY
PUB_FUN
http_encode() {
  __http_encode__string="$(@wrap "$1")"
  @jq "$__http_api__DIR/encode.jq" "$__http_encode__string" -r -L "$__http_api__DIR"
}

:<<'PUB_FUN'
Prints string $1 with its percent-escapes decoded, the inverse of the
encoding http_query_string and http_encode apply. A reader of a recorded
URL uses it to compare the parameters a request meant.

  http_query_decode 'q=name%20%3D%20%27a%27'  ->  q=name = 'a'
PUB_FUN
http_query_decode() {
  printf '%s\n' "$1" | awk -f "$__http_api__DIR/query_decode.awk"
}

:<<'PUB_FUN'
Convenience wrapper for GET requests.

Usage:
  http_get "$url"
  http_get "$url" '{"auth":"Bearer x"}'
PUB_FUN
http_get() {
  __http_get__options="${2:-}"
  [ -n "$__http_get__options" ] || __http_get__options="$(@obj)"
  http_request "GET" "$1" "" "$__http_get__options"
}

:<<'PUB_FUN'
Convenience wrapper for POST requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http_post "$url" "$json_body"
  http_post "$url" "$json_body" '{"auth":"Bearer x"}'
PUB_FUN
http_post() {
  __http_post__body="${2:-}"
  __http_post__options="${3:-}"
  [ -n "$__http_post__options" ] || __http_post__options="$(@obj)"

  __http_post__content_type="$(@get "$__http_post__options" '.content_type' 'application/json')"
  __http_post__options="$(@set "$__http_post__options" '.content_type' "$__http_post__content_type")"

  http_request "POST" "$1" "$__http_post__body" "$__http_post__options"
}

:<<'PUB_FUN'
Convenience wrapper for PUT requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http_put "$url" "$json_body" '{"auth":"Bearer x"}'
PUB_FUN
http_put() {
  __http_put__body="${2:-}"
  __http_put__options="${3:-}"
  [ -n "$__http_put__options" ] || __http_put__options="$(@obj)"

  __http_put__content_type="$(@get "$__http_put__options" '.content_type' 'application/json')"
  __http_put__options="$(@set "$__http_put__options" '.content_type' "$__http_put__content_type")"

  http_request "PUT" "$1" "$__http_put__body" "$__http_put__options"
}

:<<'PUB_FUN'
Convenience wrapper for PATCH requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http_patch "$url" "$json_body" '{"auth":"token x"}'
PUB_FUN
http_patch() {
  __http_patch__body="${2:-}"
  __http_patch__options="${3:-}"
  [ -n "$__http_patch__options" ] || __http_patch__options="$(@obj)"

  __http_patch__content_type="$(@get "$__http_patch__options" '.content_type' 'application/json')"
  __http_patch__options="$(@set "$__http_patch__options" '.content_type' "$__http_patch__content_type")"

  http_request "PATCH" "$1" "$__http_patch__body" "$__http_patch__options"
}

:<<'PUB_FUN'
Convenience wrapper for DELETE requests.

Usage:
  http_delete "$url" '{"auth":"Bearer x"}'
PUB_FUN
http_delete() {
  __http_delete__options="${2:-}"
  [ -n "$__http_delete__options" ] || __http_delete__options="$(@obj)"
  http_request "DELETE" "$1" "" "$__http_delete__options"
}

:<<'PUB_FUN'
Uploads a file, via POST unless options.method names another verb. Supports
two modes via options.upload_mode:

  "form"   (default) — multipart form upload (-F). Field name controlled
           by options.form_field (default "file").
  "binary" — raw body upload (--data-binary). Content-Type set from
           options.content_type (default "application/octet-stream").

Usage:
  http_upload "$url" "$filepath" '{"auth":"Bearer x","upload_mode":"binary"}'
  http_upload "$url" "$filepath" '{"auth":"token x","form_field":"attachment"}'
PUB_FUN
http_upload() {
  __http_upload__url="$1"
  __http_upload__filepath="$2"
  __http_upload__options="${3:-}"
  [ -n "$__http_upload__options" ] || __http_upload__options="$(@obj)"

  __http_api__reset_failure_detail

  @let "$__http_upload__options" __http_upload__ auth accept upload_mode method content_type form_field
  @defined "$__http_upload__accept" || __http_upload__accept='application/json'
  @defined "$__http_upload__upload_mode" || __http_upload__upload_mode='form'
  @defined "$__http_upload__method" || __http_upload__method='POST'

  # The curl argv is built in the positional parameters (POSIX sh has no
  # arrays): reset them with set -- and append per option.
  set -- -sS -w '\n%{http_code}' -X "$__http_upload__method" -H "Accept: $__http_upload__accept"

  if @defined "$__http_upload__auth"; then
    set -- "$@" -H "Authorization: $__http_upload__auth"
  fi

  case "$__http_upload__upload_mode" in
    binary)
      @defined "$__http_upload__content_type" || __http_upload__content_type='application/octet-stream'
      set -- "$@" -H "Content-Type: $__http_upload__content_type" --data-binary "@$__http_upload__filepath"
      ;;
    form)
      @defined "$__http_upload__form_field" || __http_upload__form_field='file'
      set -- "$@" -F "${__http_upload__form_field}=@${__http_upload__filepath}"
      ;;
    *)
      error "http_upload: unknown upload_mode '$__http_upload__upload_mode'"
      return 1
      ;;
  esac

  if ! __http_api__with_retry "$__http_upload__options" __http_api__request_attempt "$__http_upload__method" "$__http_upload__url" "$@"; then
    error "HTTP $__http_upload__method $__http_upload__url failed after retries$(__http_api__format_failure_detail)"
    return 1
  fi
  @unlet __http_upload__ auth accept upload_mode method content_type form_field
}

:<<'PUB_FUN'
Downloads a file from a URL to a local path with retry on failure.

Unlike http_get, this writes directly to disk via curl -o, making it
safe for binary content (tarballs, images, etc.).

Parameters:
  url       Full download URL
  dest      Local file path to write to
  options   Optional JSON object with any of:
              auth     - Authorization header value
              retries  - Number of attempts. Defaults to 3.
              max_time - Fixed curl --max-time in seconds.

Usage:
  http_download "$url" "/tmp/archive.tar.xz"
  http_download "$url" "$dest" '{"retries":5}'
PUB_FUN
http_download() {
  __http_download__url="$1"
  __http_download__dest="$2"
  __http_download__options="${3:-}"
  [ -n "$__http_download__options" ] || __http_download__options="$(@obj)"

  __http_download__auth="$(@get "$__http_download__options" '.auth' '')"

  set -- -fSL -o "$__http_download__dest"

  if @defined "$__http_download__auth"; then
    set -- "$@" -H "Authorization: $__http_download__auth"
  fi

  if ! __http_api__with_retry "$__http_download__options" __http_api__download_attempt "$__http_download__url" "$@"; then
    rm -f "$__http_download__dest"
    error "download failed: $__http_download__url"
    return 1
  fi
}

__http_api__download_attempt() {
  __http_api__download_attempt__attempt="$1"
  __http_api__download_attempt__retries="$2"
  __http_api__download_attempt__timeout="$3"
  __http_api__download_attempt__max_time="$4"
  __http_api__download_attempt__url="$5"
  shift 5

  __http_api__download_attempt__curl_err="$(mktemp)"

  if curl "$@" --connect-timeout "$__http_api__download_attempt__timeout" --max-time "$__http_api__download_attempt__max_time" "$__http_api__download_attempt__url" 2>"$__http_api__download_attempt__curl_err"; then
    rm -f "$__http_api__download_attempt__curl_err"
    return 0
  fi

  if [ -s "$__http_api__download_attempt__curl_err" ]; then
    warn "Attempt $__http_api__download_attempt__attempt/$__http_api__download_attempt__retries: $(cat "$__http_api__download_attempt__curl_err")"
  fi
  rm -f "$__http_api__download_attempt__curl_err"
  return 1
}

:<<'PUB_FUN'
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
             headers      - Object of further headers, name to value, for an API
                            that carries its key or its version outside
                            Authorization (e.g. {"x-api-key":"k"}).
             max_time     - Fixed curl --max-time in seconds. Overrides escalating default.
             retries      - Number of attempts. Defaults to 3.
PUB_FUN
http_request() {
  __http_request__method="$1"
  __http_request__url="$2"
  __http_request__body="${3:-}"
  __http_request__options="${4:-}"
  [ -n "$__http_request__options" ] || __http_request__options="$(@obj)"

  __http_api__reset_failure_detail

  @let "$__http_request__options" __http_request__ auth accept content_type
  @defined "$__http_request__accept" || __http_request__accept='application/json'

  set -- -sS -w '\n%{http_code}' -X "$__http_request__method" -H "Accept: $__http_request__accept"

  if @defined "$__http_request__auth"; then
    set -- "$@" -H "Authorization: $__http_request__auth"
  fi

  if @defined "$__http_request__content_type"; then
    set -- "$@" -H "Content-Type: $__http_request__content_type"
  fi

  if [ -n "$__http_request__body" ]; then
    set -- "$@" --data "$__http_request__body"
  fi

  @apply __http_api__send \
    "$__http_request__options" \
    "$__http_request__method" \
    "$__http_request__url" \
    "$@" \
    "$(__http_api__header_flags "$__http_request__options")" \
    || return 1
  @unlet __http_request__ auth accept content_type
}

:<<'FUN'
Prints the curl arguments the request options $1's further headers take, as an
array; empty when the options name none.

  __http_api__header_flags '{"headers":{"x-api-key":"k"}}'  ->  ["-H","x-api-key: k"]
FUN
__http_api__header_flags() {
  @jq "$__http_api__DIR/header_flags.jq" "$1"
}

:<<'FUN'
Runs one request and reports the failure the way every caller of http_request
reads it: the options $1 say how often to retry, $2 and $3 are the method and
the URL, and $4... are curl's own arguments. Runs in the caller's shell, so
what http_last_body and http_last_status print outlives the call.
FUN
__http_api__send() {
  __http_api__send__options="$1"
  __http_api__send__method="$2"
  __http_api__send__url="$3"
  shift 3

  if ! __http_api__with_retry "$__http_api__send__options" __http_api__request_attempt "$__http_api__send__method" "$__http_api__send__url" "$@"; then
    error "HTTP $__http_api__send__method $__http_api__send__url failed after retries$(__http_api__format_failure_detail)"
    return 1
  fi
}

:<<'FUN'
Prints the status code on the last line of curl's output $1, the line -w
'\n%{http_code}' appends; empty when curl got no answer, which it writes
as 000 and this treats as no status, so a connection failure is retried
and reported as curl's own reason rather than as a status.
FUN
__http_api__status_of() {
  __http_api__status_of__code="$(printf '%s\n' "$1" | tail -n1)"
  case "$__http_api__status_of__code" in
    000) printf '\n' ;;
    *) printf '%s\n' "$__http_api__status_of__code" ;;
  esac
}

__http_api__request_attempt() {
  __http_api__request_attempt__attempt="$1"
  __http_api__request_attempt__retries="$2"
  __http_api__request_attempt__timeout="$3"
  __http_api__request_attempt__max_time="$4"
  __http_api__request_attempt__method="$5"
  __http_api__request_attempt__url="$6"
  shift 6

  __http_api__request_attempt__curl_err="$(mktemp)"

  __http_api__request_attempt__raw="$(curl "$@" --connect-timeout "$__http_api__request_attempt__timeout" --max-time "$__http_api__request_attempt__max_time" "$__http_api__request_attempt__url" 2>"$__http_api__request_attempt__curl_err")" || true
  __http_api__request_attempt__http_code="$(__http_api__status_of "$__http_api__request_attempt__raw")"
  __http_api__request_attempt__result="$(printf '%s\n' "$__http_api__request_attempt__raw" | sed '$d')"

  case "$__http_api__request_attempt__http_code" in
    2*)
      rm -f "$__http_api__request_attempt__curl_err"
      echo "$__http_api__request_attempt__result"
      return 0
      ;;
  esac

  __http_api__LAST_HTTP_CODE="${__http_api__request_attempt__http_code:-}"
  __http_api__LAST_BODY="$__http_api__request_attempt__result"

  if [ -s "$__http_api__request_attempt__curl_err" ]; then
    __http_api__LAST_CURL_ERR="$(cat "$__http_api__request_attempt__curl_err")"
    warn "Attempt $__http_api__request_attempt__attempt/$__http_api__request_attempt__retries: ${__http_api__LAST_CURL_ERR}"
  fi
  rm -f "$__http_api__request_attempt__curl_err"

  case "$__http_api__request_attempt__http_code" in
    5*|"") return 1 ;;
    *) return 2 ;;
  esac
}

: <<'FUN'
Retry loop with escalating timeouts. Delegates each attempt to a callback.

Callback signature:
  callback "$attempt" "$retries" "$timeout" "$max_time" [extra_args...]

Callback return codes:
  0 — success, stop retrying
  1 — retryable failure, try again (e.g. 5xx, network error)
  2 — non-retryable failure, bail immediately (e.g. 4xx)
FUN
__http_api__with_retry() {
  __http_api__with_retry__options="$1"
  __http_api__with_retry__callback="$2"
  shift 2

  @let "$__http_api__with_retry__options" __http_api__with_retry__ retries max_time
  @defined "$__http_api__with_retry__retries" || __http_api__with_retry__retries="$__http_api__RETRIES"
  __http_api__with_retry__max_time_override="$__http_api__with_retry__max_time"

  __http_api__with_retry__attempt=1
  while [ "$__http_api__with_retry__attempt" -le "$__http_api__with_retry__retries" ]; do
    [ "$__http_api__with_retry__attempt" -gt 1 ] && sleep "$__http_api__COOLDOWN_SECS"

    __http_api__with_retry__timeout=$(( __http_api__TIMEOUT_STEP_SECS * __http_api__with_retry__attempt ))
    if @defined "$__http_api__with_retry__max_time_override"; then
      __http_api__with_retry__max_time="$__http_api__with_retry__max_time_override"
    else
      __http_api__with_retry__max_time=$(( __http_api__with_retry__timeout * 4 ))
    fi

    __http_api__with_retry__rc=0
    "$__http_api__with_retry__callback" \
      "$__http_api__with_retry__attempt" \
      "$__http_api__with_retry__retries" \
      "$__http_api__with_retry__timeout" \
      "$__http_api__with_retry__max_time" \
      "$@" || __http_api__with_retry__rc=$?

    case $__http_api__with_retry__rc in
      0) return 0 ;;
      2) return 1 ;;
      *) ;;
    esac

    __http_api__with_retry__attempt=$(( __http_api__with_retry__attempt + 1 ))
  done

  @unlet __http_api__with_retry__ retries max_time
  return 1
}
