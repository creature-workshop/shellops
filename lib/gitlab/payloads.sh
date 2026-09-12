#!/bin/sh

:<<'DOC'
The other bodies and variables GitLab calls send: the release link type, the merged-since and branch variables, and a review's update body.
DOC

:<<'DOC'
Prints a link_type option word as GitLab's ReleaseAssetLinkType enum value:
the enum is upper case (OTHER, RUNBOOK, PACKAGE, IMAGE) and rejects the
lower-case word the options carry.

Usage: __gitlab_api__link_type_enum "other"   # -> OTHER
DOC
__gitlab_api__link_type_enum() {
  printf '%s' "$1" | tr '[:lower:]' '[:upper:]'
}

: <<'DOC'
Encodes the optional $since timestamp as a GraphQL variable value: the raw ISO
string when present, or JSON null when empty (no prior tag) so the optional Time
arg is omitted rather than sent as an invalid empty string.
DOC
__gitlab_api__since_var() {
  if ! @defined "$1"; then
    printf 'null'
    return
  fi
  @encode_string "$1"
}

: <<'DOC'
Encodes the optional branch filter as a GraphQL variable value: a one-element
list when a branch is named, or JSON null when empty, so sourceBranches is
omitted rather than sent as a list containing an empty string (which matches no
branch instead of every branch).
DOC
__gitlab_api__branches_var() {
  if ! @defined "$1"; then
    printf 'null'
    return
  fi
  @arr "$1"
}

:<<'DOC'
Maps the adaptor-neutral {title, body} onto GitLab's REST field names, dropping
whatever the caller left out so a PUT never blanks a field it was not given.

Usage: __gitlab_api__merge_request_update_body "$options"
DOC
__gitlab_api__merge_request_update_body() {
  __gitlab_api__merge_request_update_body__title="$(@get "$1" '.title')"
  __gitlab_api__merge_request_update_body__body="$(@get "$1" '.body')"
  __gitlab_api__merge_request_update_body__out="$(@obj)"

  if @defined "$__gitlab_api__merge_request_update_body__title"; then
    __gitlab_api__merge_request_update_body__out="$(
      @set \
        "$__gitlab_api__merge_request_update_body__out" \
        '.title' \
        "$__gitlab_api__merge_request_update_body__title"
    )"
  fi

  if @defined "$__gitlab_api__merge_request_update_body__body"; then
    __gitlab_api__merge_request_update_body__out="$(
      @set \
        "$__gitlab_api__merge_request_update_body__out" \
        '.description' \
        "$__gitlab_api__merge_request_update_body__body"
    )"
  fi

  printf '%s\n' "$__gitlab_api__merge_request_update_body__out"
}
