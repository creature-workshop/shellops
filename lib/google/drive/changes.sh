#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive changes: what happened in a shared drive since a token was taken,
so a scheduled pass learns a tracker moved without listing the drive.

A token names a point in a drive's history. google__drive__changes_start_token
prints the current one; google__drive__list_changes reads every change after a
token and prints the token to read from next time. The caller keeps that
token beside the id of what it watches, since a token is the caller's
place and never state inside the client. A token older than the window
Google keeps, or not one Google gave, is refused with a note to take a
fresh start token.
FRAGMENT

__google__drive__changes__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'FUN'
Prints query $2 narrowed to shared drive $1 when $1 names one, and as it
is otherwise, for the account's own drive.
FUN
__google__drive__changes__in_drive() {
  if @defined "$1"; then
    @set "$2" '.driveId' "$1"
  else
    printf '%s\n' "$2"
  fi
}

: <<'PUB_FUN'
Prints the token that names now in the history of shared drive $1, or of
the account's own drive when $1 is empty, as the account in options $2:
the point the first google__drive__list_changes reads from.

    google__drive__changes_start_token "$drive" "$opts"  ->  4821
PUB_FUN
google__drive__changes_start_token() {
  __google__drive__changes_start_token__query="$(__google__drive__changes__in_drive "$1" "$(@obj)")"
  __google__drive__changes_start_token__answer="$(google__get drive changes/startPageToken "$__google__drive__changes_start_token__query" "$2")" || return 1
  @get "$__google__drive__changes_start_token__answer" '.startPageToken'
}

: <<'FUN'
Prints the fields a page of changes carries: the tokens that lead on,
and under changes the fields change.fields names.
FUN
__google__drive__changes__page_fields() {
  __google__drive__changes__page_fields__change="$(google__fields "$__google__drive__changes__DIR/change.fields")"
  printf 'nextPageToken,newStartPageToken,changes(%s)\n' "$__google__drive__changes__page_fields__change"
}

: <<'FUN'
Prints the query the first page of changes after token $1 in shared
drive $2 asks with: items from every shared drive and not only the
account's own, under the page fields.
FUN
__google__drive__changes__list_query() {
  __google__drive__changes__list_query__fields="$(__google__drive__changes__page_fields)"
  __google__drive__changes__list_query__query="$(@obj \
    '.pageToken' "$(@wrap "$1")" \
    '.fields' "$__google__drive__changes__list_query__fields" \
    '.includeItemsFromAllDrives' true \
    '.restrictToMyDrive' false
  )"
  __google__drive__changes__in_drive "$2" "$__google__drive__changes__list_query__query"
}

: <<'FUN'
Prints true when the refusal Google last answered with blames the page
token, the sign of a token too old or never Google's; false for any
other refusal, or an answer that is no envelope at all.
FUN
__google__drive__changes__token_refused() {
  __google__drive__changes__token_refused__body="$(http__last_body)"
  @jq "$__google__drive__changes__DIR/token_refused.jq" "$__google__drive__changes__token_refused__body" -r 2> /dev/null \
    || @false
}

: <<'FUN'
Adds to the wrapper's account of a refused page after token $1 what a
caller does about it, when the refusal blames the token: take a fresh
start token.
FUN
__google__drive__changes__refuse() {
  if @is_true "$(__google__drive__changes__token_refused)"; then
    error "drive: change token $1 is too old or not one Google gave; take a fresh google__drive__changes_start_token"
  fi
}

: <<'FUN'
Prints one page of changes for query $2 as the account in options $3, or
refuses it the way the token $1 it was asked after deserves. The refusal
is read here, in the shell the request ran in, since a caller reading
the page through a command substitution sees none of it.
FUN
__google__drive__changes__page() {
  if google__get drive changes "$2" "$3"; then
    return 0
  fi
  __google__drive__changes__refuse "$1"
  return 1
}

: <<'PUB_FUN'
Prints every change in shared drive $2, or the account's own drive when
$2 is empty, after token $1 as the account in options $3, as {changes,
token}: the changes oldest first, each {fileId, time, removed, file:
{name, mimeType, modifiedTime, parents, trashed}}, and the token to read
from next time. A file trashed is a change whose file says trashed; a
file gone from the account's view is one that says removed, with no file
beside it.

    google__drive__list_changes 4821 "$drive" "$opts"  ->  {"changes":[{"fileId":"1OtM…","time":"2026-09-10T…","removed":false,"file":{…}}],"token":"4830"}
PUB_FUN
google__drive__list_changes() {
  __google__drive__list_changes__query="$(__google__drive__changes__list_query "$1" "$2")"
  __google__drive__list_changes__changes="$(@arr)"
  while true; do
    __google__drive__list_changes__page="$(__google__drive__changes__page "$1" "$__google__drive__list_changes__query" "$3")" || return 1
    __google__drive__list_changes__found="$(@get "$__google__drive__list_changes__page" '.changes' "$(@arr)")"
    __google__drive__list_changes__changes="$(@concat "$__google__drive__list_changes__changes" "$__google__drive__list_changes__found")"
    __google__drive__list_changes__next="$(@get "$__google__drive__list_changes__page" '.nextPageToken' '')"
    if ! @defined "$__google__drive__list_changes__next"; then
      break
    fi
    __google__drive__list_changes__query="$(@set "$__google__drive__list_changes__query" '.pageToken' "$(@wrap "$__google__drive__list_changes__next")")"
  done
  __google__drive__list_changes__token="$(@get "$__google__drive__list_changes__page" '.newStartPageToken')"
  @obj '.changes' "$__google__drive__list_changes__changes" '.token' "$(@wrap "$__google__drive__list_changes__token")"
}
