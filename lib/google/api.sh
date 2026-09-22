#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/auth.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Requests to Google's REST services as the service account.

Every Drive and Sheets call passes through here, so this is the one place a
Google URL is built, the bearer token attached, a quota refusal waited out,
and a Google error envelope read into a failure message. The clients above
it are left as tables of calls. A Drive request always says
supportsAllDrives=true and a Drive listing includeItemsFromAllDrives=true,
so a file in a shared drive behaves like any other.

A request that Google refuses for a rate limit (429, or 403 naming one),
that fails on the server (5xx), or that gets no answer at all is retried up
to GOOGLE_API_RETRIES times, waiting GOOGLE_API_BACKOFF_BASE_SECS doubled
per attempt plus up to GOOGLE_API_JITTER_MAX_SECS between tries. A 401 is
answered once by forgetting the cached token and minting afresh. Any other
refusal fails at once, carrying Google's own message, so a caller never
loops on a quota by hand.

Every Google REST API shares what this file touches: bearer auth, the
fields mask, pageToken paging and the error envelope. What differs is the
path and the body, and a service module supplies those. Each example
below is the request on the wire and the call that sends it: the service
names the host, the path follows the version, the query struct becomes the
parameters with Drive's supportsAllDrives added, the body goes as JSON,
and the options carry the bearer token.

    GET https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&supportsAllDrives=true
      google__get drive "files/1OtM" "$(@obj '.fields' 'id,name')" "$opts"

    GET https://www.googleapis.com/drive/v3/files?q=%27F%27%20in%20parents&includeItemsFromAllDrives=true&supportsAllDrives=true
    GET ...&pageToken=<nextPageToken of the page before>
      google__paginate drive files "$(@obj '.q' "'F' in parents")" files "$opts"

    POST https://www.googleapis.com/drive/v3/files/1OtM/comments/C1/replies?fields=id&supportsAllDrives=true  {"content":"Done."}
      google__post drive "files/1OtM/comments/C1/replies" "$(@obj '.content' 'Done.')" "$(@obj '.fields' 'id')" "$opts"

    PATCH https://www.googleapis.com/upload/drive/v3/files/1OtM?uploadType=media&supportsAllDrives=true  Content-Type: text/csv, the file
      google__request "$(@set "$(google__new_google_request PATCH upload "files/1OtM")" '.query.uploadType' 'media' '.body' "$csv" '.content_type' 'text/csv')" "$opts"

    PUT https://sheets.googleapis.com/v4/spreadsheets/1OtM/values/Sheet1!A1:C3?valueInputOption=RAW  {"values":[["a","b","c"]]}
      google__put sheets "spreadsheets/1OtM/values/Sheet1!A1:C3" "$(@obj '.values' "$rows")" "$(@obj '.valueInputOption' 'RAW')" "$opts"

    POST https://sheets.googleapis.com/v4/spreadsheets/1OtM:batchUpdate  {"requests":[{"addSheet":{"properties":{"title":"Q4"}}}]}
      google__post sheets "spreadsheets/1OtM:batchUpdate" "$(@obj '.requests' "$requests")" "$(@obj)" "$opts"
MODULE

__google__DIR="$SHELLOPS_DIR/lib/google"

GOOGLE_API_RETRIES=5
GOOGLE_API_BACKOFF_BASE_SECS=1
GOOGLE_API_JITTER_MAX_SECS=1

: <<'FUN'
The base URL of each Google service a client may name: drive, sheets, and
upload (Drive's media endpoint).
FUN
__google__bases() {
  @obj \
    '.drive' 'https://www.googleapis.com/drive/v3' \
    '.sheets' 'https://sheets.googleapis.com/v4' \
    '.upload' 'https://www.googleapis.com/upload/drive/v3'
}

: <<'FUN'
Prints true when mask $1 is a well-formed FieldMask: dotted paths of
names, grouped with parentheses, separated by commas, and nothing else.

    __google__valid_fields 'files(id,name),nextPageToken'  ->  true
    __google__valid_fields 'files(id,name'                 ->  false
FUN
__google__valid_fields() {
  if printf '%s' "$1" | grep -q '[^A-Za-z0-9_.,()*]'; then
    @false
    return 0
  fi
  case "$1" in
    ,*|*,|*,,*|*..*)
      @false
      return 0
      ;;
  esac
  __google__valid_fields__opened="$(printf '%s' "$1" | tr -cd '(' | wc -c)"
  __google__valid_fields__closed="$(printf '%s' "$1" | tr -cd ')' | wc -c)"
  if [ "$__google__valid_fields__opened" -ne "$__google__valid_fields__closed" ]; then
    @false
    return 0
  fi
  @true
}

: <<'PUB_FUN'
Prints the fields mask written in file $1, Google's mask syntax laid out
across lines with # comments, as the one line a query carries: comments,
blank lines and whitespace dropped. A mask the grammar does not admit is
an error here rather than a 400 from Google.

    google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields"  ->  sheets.properties(sheetId,title,index,hidden,gridProperties(rowCount,columnCount))
PUB_FUN
google__fields() {
  __google__fields__mask="$(grep -v '^[[:space:]]*#' "$1" | tr -d ' \t\n')"
  if ! @is_true "$(__google__valid_fields "$__google__fields__mask")"; then
    error "google: $1 is not a well-formed field mask: $__google__fields__mask"
    return 1
  fi
  printf '%s\n' "$__google__fields__mask"
}

: <<'PUB_FUN'
Prints the base URL of service $1, or fails naming the service when it is
not one this library knows.

    google__base_url sheets  ->  https://sheets.googleapis.com/v4
PUB_FUN
google__base_url() {
  __google__base_url__bases="$(__google__bases)"
  __google__base_url__base="$(@get "$__google__base_url__bases" ".$1" '')"
  if ! @defined "$__google__base_url__base"; then
    error "google: unknown service '$1'; expected drive, sheets or upload"
    return 1
  fi
  printf '%s\n' "$__google__base_url__base"
}

: <<'FUN'
Prints true when service $1 is served by Drive, whose every request must
say it understands shared drives; false for Sheets.
FUN
__google__is_drive() {
  case "$1" in
    drive|upload) @true ;;
    *) @false ;;
  esac
}

: <<'FUN'
Prints query $2 as the query string for service $1: the caller's fields
percent-encoded, with supportsAllDrives=true added for a Drive service.

    __google__query_string drive "$(@obj '.fields' 'id,name')"  ->  fields=id%2Cname&supportsAllDrives=true
FUN
__google__query_string() {
  __google__query_string__query="$2"
  if @is_true "$(__google__is_drive "$1")"; then
    __google__query_string__query="$(@set "$__google__query_string__query" '.supportsAllDrives' 'true')"
  fi
  http__query_string "$__google__query_string__query"
}

: <<'PUB_FUN'
Prints the URL for path $2 on service $1 with query $3, the way every
request here and any download beside it addresses Google.

    google__url drive "files/1OtM" "$(@obj '.fields' 'id,name')"  ->  https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&supportsAllDrives=true
PUB_FUN
google__url() {
  __google__url__base="$(google__base_url "$1")" || return 1
  __google__url__query="$(__google__query_string "$1" "$3")"
  if @defined "$__google__url__query"; then
    printf '%s/%s?%s\n' "$__google__url__base" "$2" "$__google__url__query"
  else
    printf '%s/%s\n' "$__google__url__base" "$2"
  fi
}

: <<'FUN'
Prints the seconds to wait before attempt $1: GOOGLE_API_BACKOFF_BASE_SECS
doubled for each attempt already made, plus a jitter of up to
GOOGLE_API_JITTER_MAX_SECS so two agents refused together do not retry
together.

    __google__backoff_secs 3  ->  4 or 5
FUN
__google__backoff_secs() {
  __google__backoff_secs__base=$((GOOGLE_API_BACKOFF_BASE_SECS << ($1 - 1)))
  __google__backoff_secs__jitter="$(__google__jitter_secs)"
  printf '%s\n' "$((__google__backoff_secs__base + __google__backoff_secs__jitter))"
}

: <<'FUN'
Prints a whole number of seconds from 0 to GOOGLE_API_JITTER_MAX_SECS
inclusive, drawn from /dev/urandom; 0 where there is no urandom to draw
from.
FUN
__google__jitter_secs() {
  if [ "$GOOGLE_API_JITTER_MAX_SECS" -le 0 ] || [ ! -r /dev/urandom ]; then
    printf '0\n'
    return 0
  fi
  __google__jitter_secs__draw="$(od -An -N2 -tu2 /dev/urandom | tr -d ' ')"
  printf '%s\n' "$((__google__jitter_secs__draw % (GOOGLE_API_JITTER_MAX_SECS + 1)))"
}

: <<'FUN'
Prints true when body $1 is a JSON object, the shape a Google error
envelope takes; false for anything else, such as a proxy's HTML page.
FUN
__google__is_envelope() {
  __google__is_envelope__type="$(@typeof "$1" 2>/dev/null || true)"
  @succeeds [ "$__google__is_envelope__type" = object ]
}

: <<'FUN'
Prints true when the error envelope $1 says the caller is over a quota
rather than out of bounds; false for any other refusal or a body that is
no envelope at all.
FUN
__google__rate_limited() {
  if ! @is_true "$(__google__is_envelope "$1")"; then
    @false
    return 0
  fi
  @jq "$__google__DIR/rate_limited.jq" "$1" -r
}

: <<'FUN'
Prints true when a request answered with status $1 and body $2 is worth
another try, the set Google's error guide says to retry with backoff: a
429, a 5xx, no answer at all, or a 403 whose envelope names a rate limit.
FUN
__google__retryable() {
  case "$1" in
    429|5*|"") @true ;;
    403) __google__rate_limited "$2" ;;
    *) @false ;;
  esac
}

: <<'FUN'
Prints what went wrong with a request that answered status $1, body $2 and
wrote $3 to stderr: Google's message and status from the envelope when
there is one, otherwise the body itself, otherwise what curl said.

    __google__failure 404 '{"error":{"message":"File not found: 1OtM","status":"NOT_FOUND"}}' ''  ->  File not found: 1OtM (NOT_FOUND, HTTP 404)
FUN
__google__failure() {
  if @is_true "$(__google__is_envelope "$2")"; then
    __google__failure__message="$(@get "$2" '.error.message' 'no message in the error envelope')"
    __google__failure__reasons="$(@get "$2" '.error.errors' "$(@arr)")"
    __google__failure__first="$(@first "$__google__failure__reasons")"
    __google__failure__reason="$(@get "$__google__failure__first" '.reason' 'error')"
    __google__failure__status="$(@get "$2" '.error.status' "$__google__failure__reason")"
    printf '%s (%s, HTTP %s)\n' "$__google__failure__message" "$__google__failure__status" "$1"
  elif @defined "$1"; then
    printf 'HTTP %s: %s\n' "$1" "$2"
  else
    printf 'no response: %s\n' "${3:-curl gave no reason}"
  fi
}

: <<'FUN'
Prints the http options for request $1 as the account in options $2: the
bearer token, the content type, and a single attempt, since the retrying
is done here. The content type is the one the request names, else
application/json for a request carrying a body, since Google reads an
untyped body as no body at all; a request without one sends no type.
FUN
__google__http_opts() {
  __google__http_opts__opts="$(__google__auth__http_opts "$2")" || return 1
  __google__http_opts__opts="$(@set "$__google__http_opts__opts" '.retries' 1)"
  __google__http_opts__content_type="$(__google__content_type "$1")"
  if @defined "$__google__http_opts__content_type"; then
    __google__http_opts__opts="$(@set "$__google__http_opts__opts" '.content_type' "$__google__http_opts__content_type")"
  fi
  printf '%s\n' "$__google__http_opts__opts"
}

: <<'FUN'
Prints the content type request $1 goes out under: its own when it names
one, application/json when it carries a body or a body file without
naming one, nothing when it carries neither.
FUN
__google__content_type() {
  @let "$1" __google__content_type__ content_type body body_file
  if @defined "$__google__content_type__content_type"; then
    printf '%s\n' "$__google__content_type__content_type"
  elif @defined "$__google__content_type__body" || @defined "$__google__content_type__body_file"; then
    printf 'application/json\n'
  fi
  @unlet __google__content_type__ content_type body body_file
}

: <<'FUN'
Makes one attempt at request $1 against URL $2 with http options $3: an
upload through http__upload when the request names a body_file, otherwise
http__request with the body in the struct. Prints the response body.
FUN
__google__send() {
  @let "$1" __google__send__ method body_file body
  if @defined "$__google__send__body_file"; then
    __google__send__opts="$(@set "$3" '.upload_mode' 'binary' '.method' "$__google__send__method")"
    http__upload "$2" "$__google__send__body_file" "$__google__send__opts"
  else
    http__request "$__google__send__method" "$2" "$__google__send__body" "$3"
  fi
  __google__send__status=$?
  @unlet __google__send__ method body_file body
  return "$__google__send__status"
}

: <<'FUN'
Sends the request in context $1 ({method, service, path, query, body,
content_type}) as the account in options $2 and prints the response body.
A retryable refusal is waited out and sent again up to GOOGLE_API_RETRIES
times; the last refusal, or any other, fails with Google's message.
FUN
__google__request() {
  @let "$1" __google__request__ method service path query
  @defined "$__google__request__query" || __google__request__query="$(@obj)"
  __google__request__url="$(google__url "$__google__request__service" "$__google__request__path" "$__google__request__query")" || return 1
  __google__request__http_opts="$(__google__http_opts "$1" "$2")" || return 1
  __google__request__out="$(mktemp)"
  __google__request__err="$(mktemp)"

  __google__request__attempt=1
  __google__request__reminted=false
  while true; do
    if __google__send \
      "$1" \
      "$__google__request__url" \
      "$__google__request__http_opts" \
      > "$__google__request__out" \
      2> "$__google__request__err"
    then
      cat "$__google__request__out"
      rm -f "$__google__request__out" "$__google__request__err"
      return 0
    fi

    __google__request__status="$(http__last_status)"
    __google__request__body="$(http__last_body)"
    __google__request__stderr="$(cat "$__google__request__err")"
    __google__request__failure="$(__google__failure "$__google__request__status" "$__google__request__body" "$__google__request__stderr")"
    if [ "$__google__request__status" = 401 ] && ! @is_true "$__google__request__reminted"; then
      warn "google: $__google__request__method $__google__request__service/$__google__request__path: $__google__request__failure; minting a fresh token"
      __google__request__reminted=true
      if __google__request__http_opts="$(__google__fresh_http_opts "$1" "$2")"; then
        continue
      fi
      rm -f "$__google__request__out" "$__google__request__err"
      return 1
    fi
    __google__request__retryable="$(__google__retryable "$__google__request__status" "$__google__request__body")"
    if [ "$__google__request__attempt" -lt "$GOOGLE_API_RETRIES" ] && @is_true "$__google__request__retryable"; then
      __google__request__wait="$(__google__backoff_secs "$__google__request__attempt")"
      warn "google: $__google__request__method $__google__request__service/$__google__request__path: $__google__request__failure; retrying in ${__google__request__wait}s ($__google__request__attempt/$GOOGLE_API_RETRIES)"
      sleep "$__google__request__wait"
      __google__request__attempt=$((__google__request__attempt + 1))
      continue
    fi

    rm -f "$__google__request__out" "$__google__request__err"
    error "google: $__google__request__method $__google__request__service/$__google__request__path failed: $__google__request__failure"
    return 1
  done
  @unlet __google__request__ method service path query
}

: <<'PUB_FUN'
Creates a request to path $3 on service $2 by method $1 with an empty query
and no body, the struct google__request sends. A caller sets the fields it
needs before sending: query (the URL's parameters), body, body_file for a
body read from disk instead (an upload), and content_type for a body that
is not JSON.

    google__new_google_request GET drive "files/1OtM"  ->  {"method":"GET","service":"drive","path":"files/1OtM","query":{},"body":"","body_file":"","content_type":""}
PUB_FUN
google__new_google_request() {
  @obj \
    '.method' "$1" \
    '.service' "$2" \
    '.path' "$3" \
    '.query' "$(@obj)" \
    '.body' '' \
    '.body_file' '' \
    '.content_type' ''
}

: <<'FUN'
Prints the http options for request $1 as the account in options $2 with a
token minted afresh, the cached one forgotten: the answer to a 401.
FUN
__google__fresh_http_opts() {
  google__forget_token
  __google__http_opts "$1" "$2"
}

: <<'PUB_FUN'
Sends request $1, built by google__new_google_request, as the account in options
$2 and prints the response. The verbs below are this call for the common
shapes; a request that needs more, such as a multipart upload with its own
content type, is built field by field and sent here.

    google__request "$(@set "$(google__new_google_request PATCH upload "files/$id")" '.body' "$csv" '.content_type' 'text/csv' '.query.uploadType' 'media')" "$opts"
PUB_FUN
google__request() {
  __google__request "$1" "$2"
}

: <<'PUB_FUN'
Downloads the bytes that request $1 addresses to path $2 as the account in
options $3, through http__download: a file's content, or an export of a
Google type. http__download retries on its own and reports a failure by
status alone, since bytes carry no envelope.

    google__download "$(@set "$(google__new_google_request GET drive "files/$id")" '.query.alt' 'media')" job_targets.csv "$opts"
PUB_FUN
google__download() {
  @let "$1" __google__download__ service path query
  @defined "$__google__download__query" || __google__download__query="$(@obj)"
  __google__download__url="$(google__url "$__google__download__service" "$__google__download__path" "$__google__download__query")" || return 1
  __google__download__http_opts="$(__google__auth__http_opts "$3")" || return 1
  http__download "$__google__download__url" "$2" "$__google__download__http_opts"
  __google__download__status=$?
  @unlet __google__download__ service path query
  return "$__google__download__status"
}

: <<'PUB_FUN'
Downloads the bytes at URL $1 to path $2 as the account in options $3: a
link Google handed out, such as a revision's export link, which names its
own host and query and so takes no service or path.

    google__download_link "https://docs.google.com/spreadsheets/export?id=1OtM&revision=3&exportFormat=csv" week_ago.csv "$opts"
PUB_FUN
google__download_link() {
  __google__download_link__http_opts="$(__google__auth__http_opts "$3")" || return 1
  http__download "$1" "$2" "$__google__download_link__http_opts"
}

: <<'PUB_FUN'
Uploads local file $2 as the body of request $1 as the account in options
$3 and prints the response: the inverse of google__download, and how every
upload sends its bytes, which never pass through a shell variable. The
request names the upload type and the content type; this sets the body.

    google__upload "$request" job_targets.csv "$opts"  ->  {"id":"1OtM…","modifiedTime":"2026-09-09T…"}
PUB_FUN
google__upload() {
  __google__upload__request="$(@set "$1" '.body_file' "$2")"
  google__request "$__google__upload__request" "$3"
}

: <<'FUN'
Builds the request for method $1 to path $3 on service $2 with query $4
and body $5, the shape every verb below sends.
FUN
__google__verb_request() {
  __google__verb_request__request="$(google__new_google_request "$1" "$2" "$3")"
  @set "$__google__verb_request__request" \
    '.query' "$4" \
    '.body' "$5"
}

: <<'PUB_FUN'
GETs path $2 on service $1 with query $3 as the account in options $4 and
prints the response. Ask for the fields you read with a fields mask in the
query.

    google__get drive "files/$id" "$(@obj '.fields' 'id,name,webViewLink')" "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)","webViewLink":"https://docs.google.com/…"}
PUB_FUN
google__get() {
  __google__request "$(__google__verb_request GET "$1" "$2" "$3" '')" "$4"
}

: <<'PUB_FUN'
POSTs JSON body $3 to path $2 on service $1 with query $4 as the account in
options $5 and prints the response.
PUB_FUN
google__post() {
  __google__request "$(__google__verb_request POST "$1" "$2" "$4" "$3")" "$5"
}

: <<'PUB_FUN'
PATCHes path $2 on service $1 with JSON body $3 and query $4 as the account
in options $5 and prints the response.
PUB_FUN
google__patch() {
  __google__request "$(__google__verb_request PATCH "$1" "$2" "$4" "$3")" "$5"
}

: <<'PUB_FUN'
PUTs JSON body $3 to path $2 on service $1 with query $4 as the account in
options $5 and prints the response.
PUB_FUN
google__put() {
  __google__request "$(__google__verb_request PUT "$1" "$2" "$4" "$3")" "$5"
}

: <<'PUB_FUN'
DELETEs path $2 on service $1 with query $3 as the account in options $4.
Google answers a deletion with an empty body, so nothing is printed.
PUB_FUN
google__delete() {
  __google__request "$(__google__verb_request DELETE "$1" "$2" "$3" '')" "$4"
}

: <<'FUN'
Prints the fields mask a page of the listing named $1 carries when the
query asks for the items' fields $2: those fields under the array's name,
with nextPageToken beside them so the page after is found.

    __google__page_fields comments 'id,content'  ->  nextPageToken,comments(id,content)
FUN
__google__page_fields() {
  printf 'nextPageToken,%s(%s)\n' "$1" "$2"
}

: <<'PUB_FUN'
GETs every page of the listing at path $2 on service $1 with query $3,
following nextPageToken, and prints the array named $4 from every page
joined into one, as the account in options $5. A fields mask in the query
names one item's fields; each page asks for them under the array's name
with nextPageToken beside, so a listing never ends at its first page for
want of the token. A Drive listing also asks for items from every shared
drive.

    google__paginate drive files "$(@obj '.q' "'$folder' in parents" '.fields' 'id,name')" files "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)"},{"id":"1PqR…","name":"…"}]
PUB_FUN
google__paginate() {
  __google__paginate__query="$3"
  if @is_true "$(__google__is_drive "$1")"; then
    __google__paginate__query="$(@set "$__google__paginate__query" '.includeItemsFromAllDrives' 'true')"
  fi
  __google__paginate__fields="$(@get "$__google__paginate__query" '.fields' '')"
  if @defined "$__google__paginate__fields"; then
    __google__paginate__page_fields="$(__google__page_fields "$4" "$__google__paginate__fields")"
    __google__paginate__query="$(@set "$__google__paginate__query" '.fields' "$__google__paginate__page_fields")"
  fi
  __google__paginate__items="$(@arr)"

  while true; do
    __google__paginate__page="$(google__get "$1" "$2" "$__google__paginate__query" "$5")" || return 1
    __google__paginate__found="$(@get "$__google__paginate__page" ".$4" "$(@arr)")"
    __google__paginate__items="$(@concat "$__google__paginate__items" "$__google__paginate__found")"
    __google__paginate__token="$(@get "$__google__paginate__page" '.nextPageToken' '')"
    if ! @defined "$__google__paginate__token"; then
      break
    fi
    __google__paginate__query="$(@set "$__google__paginate__query" '.pageToken' "$__google__paginate__token")"
  done

  printf '%s\n' "$__google__paginate__items"
}
