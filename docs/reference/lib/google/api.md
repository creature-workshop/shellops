# lib/google/api.sh (module)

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

## Public functions

### `google__fields`

Prints the fields mask written in file $1, Google's mask syntax laid out
across lines with # comments, as the one line a query carries: comments,
blank lines and whitespace dropped. A mask the grammar does not admit is
an error here rather than a 400 from Google.

    google__fields "$SHELLOPS_DIR/lib/google/sheets/tabs.fields"  ->  sheets.properties(sheetId,title,index,hidden,gridProperties(rowCount,columnCount))

### `google__base_url`

Prints the base URL of service $1, or fails naming the service when it is
not one this library knows.

    google__base_url sheets  ->  https://sheets.googleapis.com/v4

### `google__url`

Prints the URL for path $2 on service $1 with query $3, the way every
request here and any download beside it addresses Google.

    google__url drive "files/1OtM" "$(@obj '.fields' 'id,name')"  ->  https://www.googleapis.com/drive/v3/files/1OtM?fields=id%2Cname&supportsAllDrives=true

### `google__new_google_request`

Creates a request to path $3 on service $2 by method $1 with an empty query
and no body, the struct google__request sends. A caller sets the fields it
needs before sending: query (the URL's parameters), body, body_file for a
body read from disk instead (an upload), and content_type for a body that
is not JSON.

    google__new_google_request GET drive "files/1OtM"  ->  {"method":"GET","service":"drive","path":"files/1OtM","query":{},"body":"","body_file":"","content_type":""}

### `google__request`

Sends request $1, built by google__new_google_request, as the account in options
$2 and prints the response. The verbs below are this call for the common
shapes; a request that needs more, such as a multipart upload with its own
content type, is built field by field and sent here.

    google__request "$(@set "$(google__new_google_request PATCH upload "files/$id")" '.body' "$csv" '.content_type' 'text/csv' '.query.uploadType' 'media')" "$opts"

### `google__download`

Downloads the bytes that request $1 addresses to path $2 as the account in
options $3, through http__download: a file's content, or an export of a
Google type. http__download retries on its own and reports a failure by
status alone, since bytes carry no envelope.

    google__download "$(@set "$(google__new_google_request GET drive "files/$id")" '.query.alt' 'media')" job_targets.csv "$opts"

### `google__download_link`

Downloads the bytes at URL $1 to path $2 as the account in options $3: a
link Google handed out, such as a revision's export link, which names its
own host and query and so takes no service or path.

    google__download_link "https://docs.google.com/spreadsheets/export?id=1OtM&revision=3&exportFormat=csv" week_ago.csv "$opts"

### `google__upload`

Uploads local file $2 as the body of request $1 as the account in options
$3 and prints the response: the inverse of google__download, and how every
upload sends its bytes, which never pass through a shell variable. The
request names the upload type and the content type; this sets the body.

    google__upload "$request" job_targets.csv "$opts"  ->  {"id":"1OtM…","modifiedTime":"2026-09-09T…"}

### `google__get`

GETs path $2 on service $1 with query $3 as the account in options $4 and
prints the response. Ask for the fields you read with a fields mask in the
query.

    google__get drive "files/$id" "$(@obj '.fields' 'id,name,webViewLink')" "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)","webViewLink":"https://docs.google.com/…"}

### `google__post`

POSTs JSON body $3 to path $2 on service $1 with query $4 as the account in
options $5 and prints the response.

### `google__patch`

PATCHes path $2 on service $1 with JSON body $3 and query $4 as the account
in options $5 and prints the response.

### `google__put`

PUTs JSON body $3 to path $2 on service $1 with query $4 as the account in
options $5 and prints the response.

### `google__delete`

DELETEs path $2 on service $1 with query $3 as the account in options $4.
Google answers a deletion with an empty body, so nothing is printed.

### `google__paginate`

GETs every page of the listing at path $2 on service $1 with query $3,
following nextPageToken, and prints the array named $4 from every page
joined into one, as the account in options $5. A fields mask in the query
names one item's fields; each page asks for them under the array's name
with nextPageToken beside, so a listing never ends at its first page for
want of the token. A Drive listing also asks for items from every shared
drive.

    google__paginate drive files "$(@obj '.q' "'$folder' in parents" '.fields' 'id,name')" files "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)"},{"id":"1PqR…","name":"…"}]

## Private functions

- `__google__bases`
- `__google__valid_fields`
- `__google__is_drive`
- `__google__query_string`
- `__google__backoff_secs`
- `__google__jitter_secs`
- `__google__is_envelope`
- `__google__rate_limited`
- `__google__retryable`
- `__google__failure`
- `__google__http_opts`
- `__google__content_type`
- `__google__send`
- `__google__request`
- `__google__fresh_http_opts`
- `__google__verb_request`
- `__google__page_fields`

