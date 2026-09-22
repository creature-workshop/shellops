#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/comments.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Drive replies: the answers under a comment thread, listed, read, posted
and edited.

A reply is Google's Reply resource under the fields reply.fields names:
what it says, the action it carries when it resolved or reopened the
thread, and who left it. Replies post as the service account, which is
no person, so what one says goes out behind the attribution the options
name, the way a comment does.

There is no delete: a deleted reply loses its content for good, the way
a deleted comment does, so a reply that should not stand is edited.

Every call names its fields, since Google refuses a reply request
without them; a read also asks for deleted replies when the options say
includeDeleted.
MODULE

__google__drive__replies__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'FUN'
The fields mask a reply verb answers with: options $1's .fields when set,
else the ones reply.fields names.
FUN
__google__drive__replies__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__replies__DIR/reply.fields")"
}

: <<'FUN'
Prints the query a read sends as the account in options $1: the fields
mask $2, and includeDeleted=true when the options ask for deleted replies
too.
FUN
__google__drive__replies__read_query() {
  __google__drive__replies__read_query__query="$(@obj '.fields' "$2")"
  if @is_true "$(@get "$1" '.includeDeleted' false)"; then
    __google__drive__replies__read_query__query="$(@set "$__google__drive__replies__read_query__query" '.includeDeleted' true)"
  fi
  printf '%s\n' "$__google__drive__replies__read_query__query"
}

: <<'PUB_FUN'
Prints the replies under comment $2 on file $1 as the account in options
$3, every page joined into one array, oldest first.

    google__drive__list_replies 1OtM AAAB "$opts"  ->  [{"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…},…]
PUB_FUN
google__drive__list_replies() {
  __google__drive__list_replies__fields="$(__google__drive__replies__fields "$3")"
  __google__drive__list_replies__query="$(__google__drive__replies__read_query "$3" "$__google__drive__list_replies__fields")"
  google__paginate drive "files/$1/comments/$2/replies" "$__google__drive__list_replies__query" replies "$3"
}

: <<'PUB_FUN'
Prints reply $3 under comment $2 on file $1 as the account in options $4.

    google__drive__get_reply 1OtM AAAB AAAD "$opts"  ->  {"id":"AAAD…","content":"Split into four comp columns in v2.","action":"resolve",…}
PUB_FUN
google__drive__get_reply() {
  __google__drive__get_reply__fields="$(__google__drive__replies__fields "$4")"
  __google__drive__get_reply__query="$(__google__drive__replies__read_query "$4" "$__google__drive__get_reply__fields")"
  google__get drive "files/$1/comments/$2/replies/$3" "$__google__drive__get_reply__query" "$4"
}

: <<'PUB_FUN'
Posts content $3 as a reply under comment $2 on file $1, behind the
attribution the options name, as the account in options $4, and prints
the reply. Empty content is refused.

    google__drive__create_reply 1OtM AAAB "Noted; the split lands in v2." "$(@set "$opts" '.attribution' 'From the bizdev session:')"  ->  {"id":"AAAE…","content":"From the bizdev session: Noted; the split lands in v2.",…}
PUB_FUN
google__drive__create_reply() {
  google__drive__require_content google__drive__create_reply "$3" || return 1
  __google__drive__create_reply__fields="$(__google__drive__replies__fields "$4")"
  __google__drive__create_reply__query="$(@obj '.fields' "$__google__drive__create_reply__fields")"
  __google__drive__create_reply__content="$(google__drive__attributed_content "$3" "$4")"
  __google__drive__create_reply__body="$(@obj '.content' "$__google__drive__create_reply__content")"
  google__post drive "files/$1/comments/$2/replies" "$__google__drive__create_reply__body" "$__google__drive__create_reply__query" "$4"
}

: <<'PUB_FUN'
Replaces the content of reply $3 under comment $2 on file $1 with $4,
behind the attribution the options name, as the account in options $5,
and prints the reply.

    google__drive__update_reply 1OtM AAAB AAAE "Noted; the split landed in v2." "$opts"  ->  {"id":"AAAE…","content":"Noted; the split landed in v2.",…}
PUB_FUN
google__drive__update_reply() {
  __google__drive__update_reply__fields="$(__google__drive__replies__fields "$5")"
  __google__drive__update_reply__query="$(@obj '.fields' "$__google__drive__update_reply__fields")"
  __google__drive__update_reply__content="$(google__drive__attributed_content "$4" "$5")"
  __google__drive__update_reply__body="$(@obj '.content' "$__google__drive__update_reply__content")"
  google__patch drive "files/$1/comments/$2/replies/$3" "$__google__drive__update_reply__body" "$__google__drive__update_reply__query" "$5"
}
