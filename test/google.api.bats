#!/usr/bin/env bats
# shellcheck disable=SC2034  # the retry knobs are read by the library under test
# Covers lib/google/api.sh: how a Google URL is built, what a request carries,
# which refusals are retried and how the last one reads, and how a listing is
# paged. The token comes from the throwaway key under lib/google/fixtures and
# every request goes to the http mock.

setup() {
  load helpers/json_setup.bash
  import "$SHELLOPS_DIR/lib/google/api.sh"
  source "$TEST_DIR/helpers/http_mock.bash"
  http_mock_reset

  export GOOGLE_SERVICE_ACCOUNT_KEY="$SHELLOPS_DIR/lib/google/fixtures/service-account.json"
  export GOOGLE_TOKEN_CACHE="$BATS_TEST_TMPDIR/google-token.json"
  GOOGLE_API_BACKOFF_BASE_SECS=0
  GOOGLE_API_JITTER_MAX_SECS=0
  OPTS="$(google__new_google_options)"
  http_mock_enqueue '{"access_token":"ya29.test","expires_in":3599,"token_type":"Bearer"}'
}

# The request log without the token mint that opens every test.
requests_after_token() {
  http_mock_request_log | tail -n +2
}

@test "google__base_url: names the three services and refuses any other" {
  [ "$(google__base_url drive)" = "https://www.googleapis.com/drive/v3" ]
  [ "$(google__base_url sheets)" = "https://sheets.googleapis.com/v4" ]
  [ "$(google__base_url upload)" = "https://www.googleapis.com/upload/drive/v3" ]
  run google__base_url docs
  assert_failure
  assert_output --partial "unknown service 'docs'"
}

@test "google__url: a Drive URL carries the encoded query and supportsAllDrives; a Sheets URL only the query" {
  url="$(google__url drive "files/1OtM" "$(@obj '.fields' 'id,name' '.q' "name = 'a b'")")"
  [ "$url" = "https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&q=name%20%3D%20%27a%20b%27&supportsAllDrives=true" ]
  [ "$(google__url upload "files/1OtM" "$(@obj '.uploadType' 'media')")" = "https://www.googleapis.com/upload/drive/v3/files/1OtM?uploadType=media&supportsAllDrives=true" ]
  [ "$(google__url sheets "spreadsheets/1OtM" "$(@obj)")" = "https://sheets.googleapis.com/v4/spreadsheets/1OtM" ]
}

@test "google__get: mints the token once, sends the request and prints the body" {
  http_mock_enqueue '{"id":"1OtM","name":"Job Targets (BIZ-29)"}'
  run google__get drive "files/1OtM" "$(@obj '.fields' 'id,name')" "$OPTS"
  assert_success
  [ "$(@get "$output" '.name')" = "Job Targets (BIZ-29)" ]
  [ "$(http_mock_request_log | head -n1)" = "POST https://oauth2.googleapis.com/token" ]
  [ "$(requests_after_token)" = "GET https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&supportsAllDrives=true" ]
}

@test "google__post, google__patch, google__put, google__delete: each sends its method, path and body" {
  http_mock_enqueue '{"id":"new"}'
  http_mock_enqueue '{"id":"1OtM","name":"renamed"}'
  http_mock_enqueue '{"updatedRange":"Sheet1!A1"}'
  http_mock_enqueue '""'
  created="$(google__post sheets spreadsheets "$(@obj '.properties.title' 'Pipeline')" "$(@obj)" "$OPTS")"
  [ "$(@get "$created" '.id')" = "new" ]
  renamed="$(google__patch drive "files/1OtM" "$(@obj '.name' 'renamed')" "$(@obj '.fields' 'id,name')" "$OPTS")"
  [ "$(@get "$renamed" '.name')" = "renamed" ]
  google__put sheets "spreadsheets/1OtM/values/Sheet1!A1" "$(@obj '.values' '[["x"]]')" "$(@obj '.valueInputOption' 'RAW')" "$OPTS" > /dev/null
  google__delete drive "files/1OtM" "$(@obj)" "$OPTS" > /dev/null
  [ "$(requests_after_token | sed -n 1p)" = "POST https://sheets.googleapis.com/v4/spreadsheets" ]
  [ "$(requests_after_token | sed -n 2p)" = "PATCH https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 3p)" = "PUT https://sheets.googleapis.com/v4/spreadsheets/1OtM/values/Sheet1!A1?valueInputOption=RAW" ]
  [ "$(requests_after_token | sed -n 4p)" = "DELETE https://www.googleapis.com/drive/v3/files/1OtM?supportsAllDrives=true" ]
  [ "$(http_mock_body_log | sed -n 2p)" = '{"properties":{"title":"Pipeline"}}' ]
  [ "$(http_mock_body_log | sed -n 3p)" = '{"name":"renamed"}' ]
}

@test "google__get: a 429 is retried and the retry's answer is printed" {
  http_mock_enqueue_error 429 '{"error":{"code":429,"message":"Quota exceeded for quota metric Read requests","status":"RESOURCE_EXHAUSTED"}}'
  http_mock_enqueue '{"id":"1OtM"}'
  run google__get sheets "spreadsheets/1OtM" "$(@obj)" "$OPTS"
  assert_success
  assert_output --partial '"id"'
  assert_output --partial "Quota exceeded for quota metric Read requests (RESOURCE_EXHAUSTED, HTTP 429); retrying in 0s (1/5)"
  [ "$(requests_after_token | wc -l)" -eq 2 ]
}

# Google's envelopes: Drive's reason list, and the google.rpc status Sheets answers with.
drive_error() {
  jq -n -c --arg code "$1" --arg reason "$2" '{"error":{"code":($code|tonumber),"message":$reason,"errors":[{"domain":"usageLimits","reason":$reason,"message":$reason}]}}'
}
rpc_error() {
  jq -n -c --arg code "$1" --arg status "$2" '{"error":{"code":($code|tonumber),"message":$status,"status":$status}}'
}

@test "__google__retryable: the refusals Google's error guide says to retry with backoff" {
  for status in 429 500 502 503 504 ""; do
    [ "$(__google__retryable "$status" "")" = true ] || fail "HTTP '$status' should be retried"
  done
  [ "$(__google__retryable 429 "$(rpc_error 429 RESOURCE_EXHAUSTED)")" = true ]
  [ "$(__google__retryable 403 "$(drive_error 403 rateLimitExceeded)")" = true ]
  [ "$(__google__retryable 403 "$(drive_error 403 userRateLimitExceeded)")" = true ]
}

@test "__google__retryable: the refusals Google's error guide says to fix instead, and a body that is no envelope" {
  for reason in dailyLimitExceeded sharingRateLimitExceeded storageQuotaExceeded insufficientFilePermissions domainPolicy; do
    [ "$(__google__retryable 403 "$(drive_error 403 "$reason")")" = false ] || fail "403 $reason should not be retried"
  done
  [ "$(__google__retryable 401 "$(drive_error 401 authError)")" = false ]
  [ "$(__google__retryable 404 "$(drive_error 404 notFound)")" = false ]
  [ "$(__google__retryable 400 "$(rpc_error 400 INVALID_ARGUMENT)")" = false ]
  [ "$(__google__retryable 403 '<html>Forbidden</html>')" = false ]
}

@test "google__get: a 401 is answered once by forgetting the cached token, minting afresh and sending again" {
  http_mock_enqueue_error 401 "$(drive_error 401 authError)"
  http_mock_enqueue '{"access_token":"ya29.fresh","expires_in":3599,"token_type":"Bearer"}'
  http_mock_enqueue '{"id":"1OtM"}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_success
  assert_output --partial "minting a fresh token"
  [ "$(http_mock_request_log | sed -n 3p)" = "POST https://oauth2.googleapis.com/token" ]
  [ "$(http_mock_request_log | wc -l)" -eq 4 ]
  cached="$(cat "$GOOGLE_TOKEN_CACHE")"
  [ "$(@get "$cached" '.access_token')" = "ya29.fresh" ]

  http_mock_enqueue_error 401 "$(drive_error 401 authError)"
  http_mock_enqueue '{"access_token":"ya29.again","expires_in":3599,"token_type":"Bearer"}'
  http_mock_enqueue_error 401 "$(drive_error 401 authError)"
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "failed: authError (authError, HTTP 401)"
}

@test "google__get: a 403 over a rate limit is retried; any other 403 fails at once with Google's message" {
  http_mock_enqueue_error 403 '{"error":{"errors":[{"domain":"usageLimits","reason":"userRateLimitExceeded","message":"User Rate Limit Exceeded"}],"code":403,"message":"User Rate Limit Exceeded"}}'
  http_mock_enqueue '{"id":"1OtM"}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_success
  [ "$(requests_after_token | wc -l)" -eq 2 ]

  http_mock_enqueue_error 403 '{"error":{"errors":[{"domain":"global","reason":"insufficientFilePermissions","message":"The user does not have sufficient permissions for this file."}],"code":403,"message":"The user does not have sufficient permissions for this file."}}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "google: GET drive/files/1OtM failed: The user does not have sufficient permissions for this file. (insufficientFilePermissions, HTTP 403)"
  [ "$(requests_after_token | wc -l)" -eq 3 ]
}

@test "google__get: a server error is retried GOOGLE_API_RETRIES times and the last one fails with its message" {
  GOOGLE_API_RETRIES=3
  http_mock_enqueue_error 503 '{"error":{"code":503,"message":"The service is currently unavailable.","status":"UNAVAILABLE"}}'
  http_mock_enqueue_error 503 '{"error":{"code":503,"message":"The service is currently unavailable.","status":"UNAVAILABLE"}}'
  http_mock_enqueue_error 503 '{"error":{"code":503,"message":"The service is currently unavailable.","status":"UNAVAILABLE"}}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "google: GET drive/files/1OtM failed: The service is currently unavailable. (UNAVAILABLE, HTTP 503)"
  [ "$(requests_after_token | wc -l)" -eq 3 ]
}

@test "google__get: a 404 fails at once with Google's message; a body that is no envelope is shown as it came" {
  http_mock_enqueue_error 404 '{"error":{"code":404,"message":"File not found: 1OtM.","status":"NOT_FOUND"}}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "File not found: 1OtM. (NOT_FOUND, HTTP 404)"

  http_mock_enqueue_error 400 '<html>Bad Request</html>'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_failure
  assert_output --partial "failed: HTTP 400: <html>Bad Request</html>"
}

@test "google__get: no answer at all is retried and reads as curl's reason, never as a status" {
  GOOGLE_API_RETRIES=3
  http_mock_enqueue_fail
  http_mock_enqueue_fail
  http_mock_enqueue '{"id":"1OtM"}'
  run google__get drive "files/1OtM" "$(@obj)" "$OPTS"
  assert_success
  assert_output --partial "no response: ERROR: http_mock: simulated failure for GET https://www.googleapis.com/drive/v3/files/1OtM?supportsAllDrives=true; retrying"
  refute_output --partial "HTTP 000"
  refute_output --partial "HTTP :"
  [ "$(requests_after_token | wc -l)" -eq 3 ]
}

@test "google__get: the request path is clean under set -u" {
  __google__auth__cache_token "$OPTS" ya29.cached 3600
  curl() { printf '{"id":"1OtM"}\n200'; }
  export -f curl
  run bash -uc '. "$SHELLOPS_DIR/.envrc" > /dev/null 2>&1; import "$SHELLOPS_DIR/lib/google/api.sh"; google__post drive files "$(@obj ".name" "scratch")" "$(@obj ".fields" "id")" "$(google__new_google_options)"'
  assert_success
  assert_output '{"id":"1OtM"}'
}

@test "google__request: sends a request built field by field, its body under the caller's content type" {
  http_mock_enqueue '{"id":"1OtM"}'
  base="$(google__new_google_request PATCH upload "files/1OtM")"
  request="$(@set "$base" '.query.uploadType' 'media' '.body' 'a,b,c' '.content_type' 'text/csv')"
  run google__request "$request" "$OPTS"
  assert_success
  [ "$(requests_after_token)" = "PATCH https://www.googleapis.com/upload/drive/v3/files/1OtM?uploadType=media&supportsAllDrives=true" ]
  [ "$(http_mock_body_log | sed -n 2p)" = "a,b,c" ]
  opts="$(__google__http_opts "$request" "$OPTS")"
  [ "$(@get "$opts" '.content_type')" = "text/csv" ]
}

@test "google__new_google_request: carries the method, service and path with an empty query and no body" {
  request="$(google__new_google_request GET drive "files/1OtM")"
  [ "$(@get "$request" '.method')" = "GET" ]
  [ "$(@get "$request" '.service')" = "drive" ]
  [ "$(@get "$request" '.path')" = "files/1OtM" ]
  [ "$(@get "$request" '.query')" = "{}" ]
  [ -z "$(@get "$request" '.body')" ]
  [ -z "$(@get "$request" '.content_type')" ]
}

@test "__google__http_opts: a JSON body goes out as application/json, a named type wins, and a bodiless request sends none" {
  json_request="$(@set "$(google__new_google_request POST sheets spreadsheets)" '.body' "$(@obj '.properties.title' 'x')")"
  json="$(__google__http_opts "$json_request" "$OPTS")"
  [ "$(@get "$json" '.content_type')" = "application/json" ]
  typed_request="$(@set "$(google__new_google_request PATCH upload files/1)" '.body' 'a,b' '.content_type' 'text/csv')"
  typed="$(__google__http_opts "$typed_request" "$OPTS")"
  [ "$(@get "$typed" '.content_type')" = "text/csv" ]
  bare_request="$(google__new_google_request GET drive files/1)"
  bare="$(__google__http_opts "$bare_request" "$OPTS")"
  [ -z "$(@get "$bare" '.content_type' '')" ]
  [ "$(@get "$bare" '.auth')" = "Bearer ya29.test" ]
  [ "$(@get "$bare" '.retries')" = "1" ]
}

@test "google__upload: sends the local file as the request's body, the inverse of google__download" {
  http_mock_enqueue '{"id":"1OtM","modifiedTime":"2026-09-09T17:00:00.000Z"}'
  printf 'a,b,c\n' > "$BATS_TEST_TMPDIR/rows.csv"
  base="$(google__new_google_request PATCH upload "files/1OtM")"
  request="$(@set "$base" '.query.uploadType' 'media' '.content_type' 'text/csv')"
  run google__upload "$request" "$BATS_TEST_TMPDIR/rows.csv" "$OPTS"
  assert_success
  [ "$(@get "$output" '.id')" = "1OtM" ]
  [ "$(requests_after_token)" = "PATCH https://www.googleapis.com/upload/drive/v3/files/1OtM?uploadType=media&supportsAllDrives=true" ]
  uploaded="$(http_mock_last_upload)"
  [ "$(cat "$uploaded")" = "a,b,c" ]
}

@test "__google__valid_fields: the grammar admits paths, groups and commas, and nothing else" {
  [ "$(__google__valid_fields 'files(id,name),nextPageToken')" = true ]
  [ "$(__google__valid_fields 'sheets.properties(sheetId,gridProperties(rowCount))')" = true ]
  [ "$(__google__valid_fields '*')" = true ]
  [ "$(__google__valid_fields 'files(id,name')" = false ]
  [ "$(__google__valid_fields 'files(id,,name)')" = false ]
  [ "$(__google__valid_fields 'id,name,')" = false ]
  [ "$(__google__valid_fields 'files(id name)')" = false ]
}

@test "google__fields: a mask the grammar does not admit is an error naming the file" {
  run google__fields "$SHELLOPS_DIR/lib/google/fixtures/malformed.fields"
  assert_failure
  assert_output --partial "is not a well-formed field mask: files(id,name"
}

@test "google__fields: a mask laid out across lines with comments becomes the one line a query carries" {
  [ "$(google__fields "$SHELLOPS_DIR/lib/google/fixtures/example.fields")" = "files(id,name,parents),nextPageToken" ]
  [ "$(google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields")" = "sheets.properties(sheetId,title,index,hidden,gridProperties(rowCount,columnCount,frozenRowCount,frozenColumnCount))" ]
  [ "$(google__fields "$SHELLOPS_DIR/lib/google/drive/file.fields")" = "id,name,mimeType,modifiedTime,webViewLink" ]
  [ "$(google__fields "$SHELLOPS_DIR/lib/google/drive/comment.fields")" = "id,content,resolved,deleted,anchor,createdTime,modifiedTime,author(displayName,emailAddress,me),quotedFileContent(mimeType,value),replies(id,content,action,deleted,createdTime,modifiedTime,author(displayName,emailAddress,me))" ]
  [ "$(google__fields "$SHELLOPS_DIR/lib/google/drive/reply.fields")" = "id,content,action,deleted,createdTime,modifiedTime,author(displayName,emailAddress,me)" ]
}

@test "google__paginate: follows nextPageToken, joins the named array, and asks Drive for items from every shared drive" {
  http_mock_enqueue '{"files":[{"id":"a"},{"id":"b"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"files":[{"id":"c"}]}'
  run google__paginate drive files "$(@obj '.q' "'f' in parents")" files "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["a","b","c"]' ]
  [ "$(requests_after_token | sed -n 1p)" = "GET https://www.googleapis.com/drive/v3/files?q=%27f%27%20in%20parents&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(requests_after_token | sed -n 2p)" = "GET https://www.googleapis.com/drive/v3/files?q=%27f%27%20in%20parents&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
}

@test "google__paginate: a fields mask names one item's fields, and every page asks for them with nextPageToken beside" {
  http_mock_enqueue '{"comments":[{"id":"a"}],"nextPageToken":"p2"}'
  http_mock_enqueue '{"comments":[{"id":"b"}]}'
  run google__paginate drive files/1OtM/comments "$(@obj '.fields' 'id,content')" comments "$OPTS"
  assert_success
  [ "$(@pluck "$output" '.id')" = '["a","b"]' ]
  first_page="$(requests_after_token | sed -n 1p)"
  second_page="$(requests_after_token | sed -n 2p)"
  [ "$(http__query_decode "$first_page")" = "GET https://www.googleapis.com/drive/v3/files/1OtM/comments?fields=nextPageToken,comments(id,content)&includeItemsFromAllDrives=true&supportsAllDrives=true" ]
  [ "$(http__query_decode "$second_page")" = "GET https://www.googleapis.com/drive/v3/files/1OtM/comments?fields=nextPageToken,comments(id,content)&includeItemsFromAllDrives=true&pageToken=p2&supportsAllDrives=true" ]
}

@test "__google__backoff_secs: doubles the base per attempt, plus a jitter no larger than the cap" {
  GOOGLE_API_BACKOFF_BASE_SECS=1
  [ "$(__google__backoff_secs 1)" = "1" ]
  [ "$(__google__backoff_secs 2)" = "2" ]
  [ "$(__google__backoff_secs 4)" = "8" ]
  GOOGLE_API_JITTER_MAX_SECS=2
  wait="$(__google__backoff_secs 1)"
  [ "$wait" -ge 1 ] && [ "$wait" -le 3 ]
}

@test "google__download_link: the bytes at a link Google handed out through http__download, with the bearer and nothing added" {
  http__download() { printf '%s\n%s\n' "$1" "$(@get "$3" '.auth')" > "$2"; }
  google__download_link "https://docs.google.com/spreadsheets/export?id=1OtM&revision=3&exportFormat=csv" "$BATS_TEST_TMPDIR/week_ago.csv" "$OPTS"
  [ "$(sed -n 1p "$BATS_TEST_TMPDIR/week_ago.csv")" = "https://docs.google.com/spreadsheets/export?id=1OtM&revision=3&exportFormat=csv" ]
  [ "$(sed -n 2p "$BATS_TEST_TMPDIR/week_ago.csv")" = "Bearer ya29.test" ]
}
