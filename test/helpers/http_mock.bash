#!/usr/bin/env bash

:<<'DOC'
Test-only HTTP stub for BATS. Source after lib/http/api.sh so this file
replaces http__request (no network).

  source "$SHELLOPS_DIR/lib/http/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"

Queue bodies with http_mock_enqueue / http_mock_enqueue_fail. Each http__request
consumes one response (FIFO). The queue is a temp file of one line per response:
compact JSON when the body is valid JSON, or a single line of raw text (e.g.
Forgejo raw file) otherwise. Multiline non-JSON bodies are not supported.
Dequeues persist when http__request runs inside command substitution (e.g.
graphql__request wraps it in $(...)); a pure in-memory queue would replay the
first response in every subshell.

Method + URL lines are appended to a log for assertions via http_mock_request_log.
Request bodies go to a second log, one compact line each, read with
http_mock_body_log -- the two logs stay in step, so line N of one belongs to
line N of the other.

http__get and http__post delegate to http__request, so the mock intercepts
them automatically. Parameters $3–$4 match the real http__request (body,
options) but are ignored unless you extend __http_mock__dispatch to match
on them.
DOC

__http_mock__ROOT=""
export __http_mock__QUEUE_FILE=""
export __http_mock__REQUEST_LOG=""
export __http_mock__BODY_LOG=""

function http_mock_reset() {
  rm -rf "${__http_mock__ROOT:-}"
  __http_mock__ROOT="$(mktemp -d)"
  __http_mock__QUEUE_FILE="$__http_mock__ROOT/queue"
  __http_mock__REQUEST_LOG="$__http_mock__ROOT/requests.log"
  __http_mock__BODY_LOG="$__http_mock__ROOT/bodies.log"
  export __http_mock__QUEUE_FILE
  export __http_mock__REQUEST_LOG
  export __http_mock__BODY_LOG
  : > "$__http_mock__QUEUE_FILE"
  : > "$__http_mock__REQUEST_LOG"
  : > "$__http_mock__BODY_LOG"
}

function http_mock_enqueue() {
  local compact
  if @to_json compact "$1" 2>/dev/null; then
    printf '%s\n' "$compact" >> "$__http_mock__QUEUE_FILE"
    return 0
  fi
  if [[ "$1" == *$'\n'* ]]; then
    error "http_mock_enqueue: non-JSON body must be a single line"
    return 1
  fi
  printf '%s\n' "$1" >> "$__http_mock__QUEUE_FILE"
}

function http_mock_enqueue_fail() {
  printf '%s\n' '{"__http_mock_fail__":true}' >> "$__http_mock__QUEUE_FILE"
}

# A non-2xx answer: the request fails the way the real one does, with the
# status and body left where http__last_body reads them.
function http_mock_enqueue_error() {
  @encode_string __http_mock_enqueue_error__status "$1"
  @encode_string __http_mock_enqueue_error__body "$2"
  @obj __http_mock_enqueue_error__error \
    .status "$__http_mock_enqueue_error__status" \
    .body "$__http_mock_enqueue_error__body"
  @obj __http_mock_enqueue_error__out .__http_mock_error__ "$__http_mock_enqueue_error__error"
  @to_json __http_mock_enqueue_error__json "$__http_mock_enqueue_error__out"
  printf '%s\n' "$__http_mock_enqueue_error__json" >> "$__http_mock__QUEUE_FILE"
}

function http_mock_enqueue_file() {
  local f="$1"
  http_mock_enqueue "$(cat "$f")"
}

function http_mock_request_log() {
  cat "$__http_mock__REQUEST_LOG"
}

function http_mock_body_log() {
  cat "$__http_mock__BODY_LOG"
}

function __http_mock__dispatch() {
  local method="$1" url="$2" body="${3:-}"
  local first rest

  printf '%s\n' "$method $url" >> "$__http_mock__REQUEST_LOG"
  # One line per request so the two logs stay index-aligned; a body that is not
  # valid JSON is logged as-is with newlines squeezed out.
  local logged
  if ! @to_json logged "$body" 2>/dev/null; then
    logged="$(printf '%s' "$body" | tr -d '\n')"
  fi
  printf '%s\n' "$logged" >> "$__http_mock__BODY_LOG"

  if [[ ! -s "$__http_mock__QUEUE_FILE" ]]; then
    error "http_mock: empty queue (unexpected $method $url)"
    return 1
  fi

  first="$(head -n1 "$__http_mock__QUEUE_FILE")"
  rest="$(tail -n +2 "$__http_mock__QUEUE_FILE")"
  printf '%s' "$rest" > "$__http_mock__QUEUE_FILE"

  if [[ "$first" == '{"__http_mock_fail__":true}' ]]; then
    error "http_mock: simulated failure for $method $url"
    return 1
  fi

  if [[ "$first" == '{"__http_mock_error__":'* ]]; then
    @get __http__LAST_HTTP_CODE "$first" .__http_mock_error__.status ''
    @get __http__LAST_BODY "$first" .__http_mock_error__.body ''
    error "HTTP $method $url failed after retries (last status $__http__LAST_HTTP_CODE)"
    return 1
  fi

  printf '%s\n' "$first"
  return 0
}

function http__request() {
  __http_mock__dispatch "$@"
}

# An upload is logged under its method (options.method, POST by default) with
# the file's contents as its body, and the file itself is kept so a test can
# compare it byte for byte through http_mock_last_upload.
function http__upload() {
  local method count
  @get method "${3:-}" '.method' 'POST'
  count="$(( $(cat "$__http_mock__ROOT/uploads" 2>/dev/null || echo 0) + 1 ))"
  printf '%s\n' "$count" > "$__http_mock__ROOT/uploads"
  cp "$2" "$__http_mock__ROOT/upload.$count"
  __http_mock__dispatch "$method" "$1" "$(cat "$2")"
}

function http_mock_last_upload() {
  printf '%s/upload.%s\n' "$__http_mock__ROOT" "$(cat "$__http_mock__ROOT/uploads")"
}

http_mock_reset
