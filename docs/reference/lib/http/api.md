# lib/http/api.sh (module)

HTTP request primitives with retry and status-code classification.

Behavior:
  2xx → succeed, echo response body
  4xx → fail immediately (client error, not retryable)
  5xx → retry with escalating timeouts
  curl error → warn and retry

All functions echo the response body on success and return 1 on failure.

## Public functions

### `http__last_body`

Prints the response body of the last request that failed on a non-2xx status,
for a caller that reads the server's own error out of it. The request must
have run in the caller's shell: a request inside command substitution keeps
its failure detail in that subshell, so redirect its output to a file instead.

Usage:
  if ! http__post "$url" "$body" "$opts" > "$tmp"; then
    error "token request refused: $(@get "$(http__last_body)" '.error_description' '')"
  fi

### `http__last_status`

Prints the status code of the last request that failed on a non-2xx status,
empty when curl got no status at all, for a caller deciding whether the
failure is worth another try. It lives in the caller's shell the way
http__last_body does, so the request must have run there.

### `http__query_string`

Prints query $1, an object of parameters, as the query string a URL
carries: every value percent-encoded, the pairs joined with &.

  http__query_string "$(@obj '.q' "name = 'a'" '.fields' 'id,name')"
    -> q=name%20%3D%20%27a%27&fields=id%2Cname

### `http__encode`

Prints string $1 percent-encoded as one URL component, fit to stand as a
path segment or a parameter value.

  http__encode "'Over cap'!A1:Y"  ->  %27Over%20cap%27%21A1%3AY

### `http__query_decode`

Prints string $1 with its percent-escapes decoded, the inverse of the
encoding http__query_string and http__encode apply. A reader of a recorded
URL uses it to compare the parameters a request meant.

  http__query_decode 'q=name%20%3D%20%27a%27'  ->  q=name = 'a'

### `http__get`

Convenience wrapper for GET requests.

Usage:
  http__get "$url"
  http__get "$url" '{"auth":"Bearer x"}'

### `http__post`

Convenience wrapper for POST requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http__post "$url" "$json_body"
  http__post "$url" "$json_body" '{"auth":"Bearer x"}'

### `http__put`

Convenience wrapper for PUT requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http__put "$url" "$json_body" '{"auth":"Bearer x"}'

### `http__patch`

Convenience wrapper for PATCH requests. Sets Content-Type to
application/json unless options.content_type overrides it.

Usage:
  http__patch "$url" "$json_body" '{"auth":"token x"}'

### `http__delete`

Convenience wrapper for DELETE requests.

Usage:
  http__delete "$url" '{"auth":"Bearer x"}'

### `http__upload`

Uploads a file, via POST unless options.method names another verb. Supports
two modes via options.upload_mode:

  "form"   (default) — multipart form upload (-F). Field name controlled
           by options.form_field (default "file").
  "binary" — raw body upload (--data-binary). Content-Type set from
           options.content_type (default "application/octet-stream").

Usage:
  http__upload "$url" "$filepath" '{"auth":"Bearer x","upload_mode":"binary"}'
  http__upload "$url" "$filepath" '{"auth":"token x","form_field":"attachment"}'

### `http__download`

Downloads a file from a URL to a local path with retry on failure.

Unlike http__get, this writes directly to disk via curl -o, making it
safe for binary content (tarballs, images, etc.).

Parameters:
  url       Full download URL
  dest      Local file path to write to
  options   Optional JSON object with any of:
              auth     - Authorization header value
              retries  - Number of attempts. Defaults to 3.
              max_time - Fixed curl --max-time in seconds.

Usage:
  http__download "$url" "/tmp/archive.tar.xz"
  http__download "$url" "$dest" '{"retries":5}'

### `http__request`

Low-level HTTP request with automatic retry on server errors.

Prefer the method wrappers (http__get, http__post, http__patch, http__delete)
for standard usage. Call http__request directly only for methods that lack
a wrapper (PUT, etc.).

Parameters:
  method   HTTP method (GET, POST, PATCH, DELETE, etc.)
  url      Full request URL
  body     Optional. Request body.
  options  Optional JSON object with any of:
             auth         - Authorization header value (e.g. "token abc", "Bearer abc")
             accept       - Accept header value. Defaults to "application/json".
             content_type - Content-Type header value. Set by http__post/http__patch; omitted if absent.
             headers      - Object of further headers, name to value, for an API
                            that carries its key or its version outside
                            Authorization (e.g. {"x-api-key":"k"}).
             max_time     - Fixed curl --max-time in seconds. Overrides escalating default.
             retries      - Number of attempts. Defaults to 3.

## Private functions

- `__http__reset_failure_detail`
- `__http__format_failure_detail`
- `__http__download_attempt`
- `__http__header_flags`
- `__http__send`
- `__http__status_of`
- `__http__request_attempt`
- `__http__with_retry`

## Constants and variables

### `__http__DIR` (private constant)

Structs and the log verbs arrive from .envrc, which sources them before any
library; this file names no import so a test may source it on its own.

