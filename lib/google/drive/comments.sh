#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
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
includeDeleted. What the account writes goes out behind the attribution
the options name, since the account is no person.
MODULE

__google__drive__comments__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'FUN'
The fields mask a comment verb answers with: options $1's .fields when
set, else the ones comment.fields names.
FUN
__google__drive__comments__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__comments__DIR/comment.fields")"
}

: <<'PUB_FUN'
Prints content $1 as it goes out from the account in options $2: behind
the attribution the options name, when they name one, since the account
is no person and a reader should know who is speaking. Empty content
stays empty, so an action alone carries no signature.

    google__drive__attributed_content "Split into four columns in v2." "$(@set "$opts" '.attribution' 'From the bizdev session:')"  ->  From the bizdev session: Split into four columns in v2.
PUB_FUN
google__drive__attributed_content() {
  __google__drive__attributed_content__attribution="$(@get "$2" '.attribution' '')"
  if @defined "$1" && @defined "$__google__drive__attributed_content__attribution"; then
    printf '%s %s\n' "$__google__drive__attributed_content__attribution" "$1"
  else
    printf '%s\n' "$1"
  fi
}

: <<'FUN'
Prints the query a read sends as the account in options $1: the fields
mask $2, and includeDeleted=true when the options ask for deleted
comments too.
FUN
__google__drive__comments__read_query() {
  __google__drive__comments__read_query__query="$(@obj '.fields' "$2")"
  if @is_true "$(@get "$1" '.includeDeleted' false)"; then
    __google__drive__comments__read_query__query="$(@set "$__google__drive__comments__read_query__query" '.includeDeleted' true)"
  fi
  printf '%s\n' "$__google__drive__comments__read_query__query"
}

: <<'PUB_FUN'
Fails naming verb $1 when content $2 is empty. Google posts a blank
comment or reply for an empty content rather than refusing it, and a
blank thread helps nobody, so the refusal happens here.
PUB_FUN
google__drive__require_content() {
  if ! @defined "$2"; then
    error "drive: $1 needs content"
    return 1
  fi
}

: <<'FUN'
Prints the comment, or listing of comments, $1 with resolved marked on
every thread, false where Google left it out.
FUN
__google__drive__comments__marked() {
  @jq "$__google__drive__comments__DIR/comment.jq" "$1"
}

: <<'PUB_FUN'
Prints the comments on file $1 as the account in options $2, every page
joined into one array, each thread with its replies and resolved marked.

    google__drive__list_comments 1OtM "$opts"  ->  [{"id":"AAAB…","content":"Split the comp column","resolved":false,"anchor":"{…}","author":{…},"replies":[…]},…]
PUB_FUN
google__drive__list_comments() {
  __google__drive__list_comments__fields="$(__google__drive__comments__fields "$2")"
  __google__drive__list_comments__query="$(__google__drive__comments__read_query "$2" "$__google__drive__list_comments__fields")"
  __google__drive__list_comments__comments="$(google__paginate drive "files/$1/comments" "$__google__drive__list_comments__query" comments "$2")" || return 1
  __google__drive__comments__marked "$__google__drive__list_comments__comments"
}

: <<'PUB_FUN'
Prints comment $2 on file $1 as the account in options $3, its replies
with it.

    google__drive__get_comment 1OtM AAAB "$opts"  ->  {"id":"AAAB…","content":"Split the comp column","resolved":false,…}
PUB_FUN
google__drive__get_comment() {
  __google__drive__get_comment__fields="$(__google__drive__comments__fields "$3")"
  __google__drive__get_comment__query="$(__google__drive__comments__read_query "$3" "$__google__drive__get_comment__fields")"
  __google__drive__get_comment__comment="$(google__get drive "files/$1/comments/$2" "$__google__drive__get_comment__query" "$3")" || return 1
  __google__drive__comments__marked "$__google__drive__get_comment__comment"
}

: <<'PUB_FUN'
Opens a thread on file $1 with content $2 as the account in options $3,
behind the attribution the options name, and prints it. On a Sheet the
thread is on the file, not on a cell. Empty content is refused.

    google__drive__create_comment 1OtM "Comp is one column here; v2 splits it in four." "$opts"  ->  {"id":"AAAB…","content":"Comp is one column here; v2 splits it in four.","resolved":false,…}
PUB_FUN
google__drive__create_comment() {
  google__drive__require_content google__drive__create_comment "$2" || return 1
  __google__drive__create_comment__fields="$(__google__drive__comments__fields "$3")"
  __google__drive__create_comment__query="$(@obj '.fields' "$__google__drive__create_comment__fields")"
  __google__drive__create_comment__content="$(google__drive__attributed_content "$2" "$3")"
  __google__drive__create_comment__body="$(@obj '.content' "$__google__drive__create_comment__content")"
  __google__drive__create_comment__comment="$(google__post drive "files/$1/comments" "$__google__drive__create_comment__body" "$__google__drive__create_comment__query" "$3")" || return 1
  __google__drive__comments__marked "$__google__drive__create_comment__comment"
}

: <<'PUB_FUN'
Replaces the content of comment $2 on file $1 with $3, behind the
attribution the options name, as the account in options $4, and prints
the comment. The content is the one thing a thread lets its author
change; a reply is how it moves on.

    google__drive__update_comment 1OtM AAAB "Comp is one column here; v2 splits it in four, base and equity apart." "$opts"  ->  {"id":"AAAB…","content":"…","modifiedTime":"2026-09-…",…}
PUB_FUN
google__drive__update_comment() {
  __google__drive__update_comment__fields="$(__google__drive__comments__fields "$4")"
  __google__drive__update_comment__query="$(@obj '.fields' "$__google__drive__update_comment__fields")"
  __google__drive__update_comment__content="$(google__drive__attributed_content "$3" "$4")"
  __google__drive__update_comment__body="$(@obj '.content' "$__google__drive__update_comment__content")"
  __google__drive__update_comment__comment="$(google__patch drive "files/$1/comments/$2" "$__google__drive__update_comment__body" "$__google__drive__update_comment__query" "$4")" || return 1
  __google__drive__comments__marked "$__google__drive__update_comment__comment"
}

: <<'FUN'
Posts a reply carrying action $3, resolve or reopen, on comment $2 of file
$1 as the account in options $5 and prints it. Content $4 goes with the
action when there is any, behind the attribution the options name; an
empty $4 sends the action alone.
FUN
__google__drive__comments__act() {
  __google__drive__comments__act__fields="$(google__fields "$__google__drive__comments__DIR/reply.fields")"
  __google__drive__comments__act__query="$(@obj '.fields' "$__google__drive__comments__act__fields")"
  __google__drive__comments__act__body="$(@obj '.action' "$3")"
  __google__drive__comments__act__content="$(google__drive__attributed_content "$4" "$5")"
  if @defined "$__google__drive__comments__act__content"; then
    __google__drive__comments__act__body="$(@set "$__google__drive__comments__act__body" '.content' "$__google__drive__comments__act__content")"
  fi
  google__post drive "files/$1/comments/$2/replies" "$__google__drive__comments__act__body" "$__google__drive__comments__act__query" "$5"
}

: <<'PUB_FUN'
Resolves comment $2 on file $1 as the account in options $4, the reply
that closes it carrying content $3, or nothing when $3 is empty, and
prints that reply. How an agent retires a thread it has answered.

    google__drive__resolve_comment 1OtM AAAB "Split into four comp columns in v2." "$opts"  ->  {"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…}
PUB_FUN
google__drive__resolve_comment() {
  __google__drive__comments__act "$1" "$2" resolve "$3" "$4"
}

: <<'PUB_FUN'
Reopens resolved comment $2 on file $1 as the account in options $4, the
reply that reopens it carrying content $3, or nothing when $3 is empty,
and prints that reply: the inverse of google__drive__resolve_comment.

    google__drive__reopen_comment 1OtM AAAB "" "$opts"  ->  {"id":"AAAE…","action":"reopen",…}
PUB_FUN
google__drive__reopen_comment() {
  __google__drive__comments__act "$1" "$2" reopen "$3" "$4"
}
