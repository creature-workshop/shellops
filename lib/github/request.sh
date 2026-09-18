#!/bin/sh

:<<'FRAGMENT'
How a GitHub request is authorised and shaped: the token check, the headers, and the release body.
FRAGMENT

__github_api__validate_token() {
  __github_api__validate_token__token="$(@get "$1" '.token')"
  if ! @defined "$__github_api__validate_token__token"; then
    error "No authorization token set"
    return 1
  fi

  echo "$__github_api__validate_token__token"
}

__github_api__http_opts() {
  @obj '.auth' "Bearer $1" '.accept' "application/vnd.github+json"
}

:<<'DOC'
The http options for a request that authenticates only when it has a token: an
empty one sends no authorization header at all, which is what a public
repository answers a caller with no credentials on.

Usage: __github_api__open_http_opts "$token"
DOC
__github_api__open_http_opts() {
  @patch "$(@obj '.accept' "application/vnd.github+json")" \
    '.auth' "$(__forge_base__auth_header Bearer "$1")"
}

__github_api__release_body() {
  @dump "$1" "{tag_name,name,body,prerelease}"
}

:<<'DOC'
The http options for a request that wants a file's bytes rather than the JSON
that describes it.

Usage: __github_api__raw_http_opts "$token"
DOC
__github_api__raw_http_opts() {
  @obj '.auth' "Bearer $1" '.accept' "application/vnd.github.raw+json"
}

:<<'DOC'
Fetches every page of a page/per_page endpoint and prints the records as one
array, stopping at the first page shorter than the page limit. $3 is any extra
query, spliced in beside the paging.

Usage: __github_api__paginate "$endpoint" "$http_opts" "state=open"
DOC
__github_api__paginate() {
  __github_api__paginate__query="${3:-}"
  if @defined "$__github_api__paginate__query"; then
    __github_api__paginate__query="&${__github_api__paginate__query}"
  fi
  __github_api__paginate__page=1
  __github_api__paginate__all="$(@arr)"

  while :; do
    __github_api__paginate__result="$(http_get "${1}?per_page=${__github_api__PAGE_LIMIT}&page=${__github_api__paginate__page}${__github_api__paginate__query}" "$2")" || return 1
    __github_api__paginate__all="$(@concat "$__github_api__paginate__all" "$__github_api__paginate__result")"
    if [ "$(@len "$__github_api__paginate__result")" -lt "$__github_api__PAGE_LIMIT" ]; then
      break
    fi
    __github_api__paginate__page=$((__github_api__paginate__page + 1))
  done

  printf '%s\n' "$__github_api__paginate__all"
}

:<<'DOC'
The event payload GitHub Actions wrote for this run, or nothing outside one.

Usage: __github_api__event
DOC
__github_api__event() {
  @defined "${GITHUB_EVENT_PATH:-}" || return 0
  [ -f "$GITHUB_EVENT_PATH" ] || return 0
  cat "$GITHUB_EVENT_PATH"
}

:<<'DOC'
One pull request's record for github_reviews_awaiting_author, read from its
reviews; nothing when no reviewer is waiting on its author.

Usage: __github_api__awaiting_record "$pull" "$options" "$http_opts"
DOC
__github_api__awaiting_record() {
  __github_api__awaiting_record__options="$(@set "$2" '.review_number' "$(@get "$1" '.number')")"
  __github_api__awaiting_record__reviews="$(__github_api__paginate \
    "$(__github_api__render_endpoint "$__github_api__PULL_REVIEWS_ENDPOINT" "$__github_api__awaiting_record__options")" \
    "$3"
  )" || return 1

  @jq "$__github_api__JQ_DIR/awaiting_author.jq" "$(@obj '.pull' "$1" '.reviews' "$__github_api__awaiting_record__reviews")"
}
