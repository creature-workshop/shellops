#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
Drive comments: the threads on a file, listed, read, opened, edited,
resolved and reopened.

A comment is a thread: its content, whether a reply has resolved it, the
anchor it hangs on, its author, and the replies under it, as Google's
Comment resource under the fields comment.fields names unless the
options name others; a thread Google leaves unmarked prints as not
resolved. A Sheet's threads are how a human reviews a tracker.

The anchor is Google's: opaque JSON naming the cell or range a thread
hangs on, printed as it came and never built or read here. A comment
created through the API lands on the file whatever anchor it carries, so
nothing here anchors a thread to a cell; those are the ones a human
opens in the Sheet.

There is no delete: a deleted comment loses its content for good, version
history holding cells and tabs but never a thread, so a thread an agent
is done with is resolved, not removed.

Every call names its fields, since Google refuses a comment request
without them; a read also asks for deleted comments when the options say
includeDeleted.
DOC

__drive_comments__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'DOC'
The fields mask a comment verb answers with: options $1's .fields when
set, else the ones comment.fields names.
DOC
__drive_comments__fields() {
  @get "$1" '.fields' "$(google_fields "$__drive_comments__DIR/comment.fields")"
}

: <<'DOC'
Prints the query a read sends as the account in options $1: the fields
mask $2, and includeDeleted=true when the options ask for deleted
comments too.
DOC
__drive_comments__read_query() {
  __drive_comments__read_query__query="$(@obj '.fields' "$2")"
  if @is_true "$(@get "$1" '.includeDeleted' false)"; then
    __drive_comments__read_query__query="$(@set "$__drive_comments__read_query__query" '.includeDeleted' true)"
  fi
  printf '%s\n' "$__drive_comments__read_query__query"
}

: <<'DOC'
Prints the comment, or listing of comments, $1 with resolved marked on
every thread, false where Google left it out.
DOC
__drive_comments__marked() {
  @jq "$__drive_comments__DIR/comment.jq" "$1"
}

: <<'DOC'
Prints the comments on file $1 as the account in options $2, every page
joined into one array, each thread with its replies and resolved marked.

    drive_list_comments 1OtM "$opts"  ->  [{"id":"AAAB…","content":"Split the comp column","resolved":false,"anchor":"{…}","author":{…},"replies":[…]},…]
DOC
drive_list_comments() {
  __drive_list_comments__fields="$(__drive_comments__fields "$2")"
  __drive_list_comments__query="$(__drive_comments__read_query "$2" "$__drive_list_comments__fields")"
  __drive_list_comments__comments="$(google_paginate drive "files/$1/comments" "$__drive_list_comments__query" comments "$2")" || return 1
  __drive_comments__marked "$__drive_list_comments__comments"
}

: <<'DOC'
Prints comment $2 on file $1 as the account in options $3, its replies
with it.

    drive_get_comment 1OtM AAAB "$opts"  ->  {"id":"AAAB…","content":"Split the comp column","resolved":false,…}
DOC
drive_get_comment() {
  __drive_get_comment__fields="$(__drive_comments__fields "$3")"
  __drive_get_comment__query="$(__drive_comments__read_query "$3" "$__drive_get_comment__fields")"
  __drive_get_comment__comment="$(google_get drive "files/$1/comments/$2" "$__drive_get_comment__query" "$3")" || return 1
  __drive_comments__marked "$__drive_get_comment__comment"
}

: <<'DOC'
Opens a thread on file $1 with content $2 as the account in options $3 and
prints it. On a Sheet the thread is on the file, not on a cell.

    drive_create_comment 1OtM "Comp is one column here; v2 splits it in four." "$opts"  ->  {"id":"AAAB…","content":"Comp is one column here; v2 splits it in four.","resolved":false,…}
DOC
drive_create_comment() {
  __drive_create_comment__fields="$(__drive_comments__fields "$3")"
  __drive_create_comment__query="$(@obj '.fields' "$__drive_create_comment__fields")"
  __drive_create_comment__body="$(@obj '.content' "$2")"
  __drive_create_comment__comment="$(google_post drive "files/$1/comments" "$__drive_create_comment__body" "$__drive_create_comment__query" "$3")" || return 1
  __drive_comments__marked "$__drive_create_comment__comment"
}

: <<'DOC'
Replaces the content of comment $2 on file $1 with $3 as the account in
options $4 and prints the comment. The content is the one thing a thread
lets its author change; a reply is how it moves on.

    drive_update_comment 1OtM AAAB "Comp is one column here; v2 splits it in four, base and equity apart." "$opts"  ->  {"id":"AAAB…","content":"…","modifiedTime":"2026-09-…",…}
DOC
drive_update_comment() {
  __drive_update_comment__fields="$(__drive_comments__fields "$4")"
  __drive_update_comment__query="$(@obj '.fields' "$__drive_update_comment__fields")"
  __drive_update_comment__body="$(@obj '.content' "$3")"
  __drive_update_comment__comment="$(google_patch drive "files/$1/comments/$2" "$__drive_update_comment__body" "$__drive_update_comment__query" "$4")" || return 1
  __drive_comments__marked "$__drive_update_comment__comment"
}

: <<'DOC'
Posts a reply carrying action $3, resolve or reopen, on comment $2 of file
$1 as the account in options $5 and prints it. Content $4 goes with the
action when there is any; an empty $4 sends the action alone.
DOC
__drive_comments__act() {
  __drive_comments__act__fields="$(google_fields "$__drive_comments__DIR/reply.fields")"
  __drive_comments__act__query="$(@obj '.fields' "$__drive_comments__act__fields")"
  __drive_comments__act__body="$(@obj '.action' "$3")"
  if @defined "$4"; then
    __drive_comments__act__body="$(@set "$__drive_comments__act__body" '.content' "$4")"
  fi
  google_post drive "files/$1/comments/$2/replies" "$__drive_comments__act__body" "$__drive_comments__act__query" "$5"
}

: <<'DOC'
Resolves comment $2 on file $1 as the account in options $4, the reply
that closes it carrying content $3, or nothing when $3 is empty, and
prints that reply. How an agent retires a thread it has answered.

    drive_resolve_comment 1OtM AAAB "Split into four comp columns in v2." "$opts"  ->  {"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…}
DOC
drive_resolve_comment() {
  __drive_comments__act "$1" "$2" resolve "$3" "$4"
}

: <<'DOC'
Reopens resolved comment $2 on file $1 as the account in options $4, the
reply that reopens it carrying content $3, or nothing when $3 is empty,
and prints that reply: the inverse of drive_resolve_comment.

    drive_reopen_comment 1OtM AAAB "" "$opts"  ->  {"id":"AAAE…","action":"reopen",…}
DOC
drive_reopen_comment() {
  __drive_comments__act "$1" "$2" reopen "$3" "$4"
}
