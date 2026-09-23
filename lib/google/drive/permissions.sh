#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive permissions: who can see or work on a file, listed, granted,
changed and withdrawn.

A permission is one grant on one file: to a user or group by email, to a
domain, or to anyone with the link, as reader, commenter, writer or
fileOrganizer. On a shared drive that is a different thing from
membership of the drive, which every verb here leaves alone: a member
sees every file through the drive, and a grant here reaches one file,
usually someone outside the drive. A member's grant shows in the listing
as inherited, sharing with a member answers that grant, and Google
refuses to change or withdraw it here. Sharing a shared-drive file with
anyone is refused unless the grant says anyone_on_shared_drive, since a
link that opens the business drive's file to the world is rarely meant.
Withdrawing a grant loses nothing a human cannot give back, so unlike a
file it may be undone here.
FRAGMENT

__google__drive__permissions__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'FUN'
The fields mask a permission verb answers with: options $1's .fields
when set, else the ones permission.fields names.
FUN
__google__drive__permissions__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__permissions__DIR/permission.fields")"
}

: <<'PUB_FUN'
Prints the permissions on file $1 as the account in options $2, every
page joined into one array.

    google__drive__list_permissions 1OtM "$opts"  ->  [{"id":"0123…","type":"user","role":"commenter","emailAddress":"someone@example.com",…},…]
PUB_FUN
google__drive__list_permissions() {
  __google__drive__list_permissions__fields="$(__google__drive__permissions__fields "$2")"
  google__paginate drive "files/$1/permissions" "$(@obj '.fields' "$__google__drive__list_permissions__fields")" permissions "$2"
}

: <<'FUN'
Prints true when file $1 lives on a shared drive as the account in
options $2, false when it is in someone's own Drive.
FUN
__google__drive__permissions__on_shared_drive() {
  __google__drive__permissions__on_shared_drive__file="$(google__drive__get_file "$1" "$(@set "$2" '.fields' 'id,driveId')")" || return 1
  __google__drive__permissions__on_shared_drive__drive="$(@get "$__google__drive__permissions__on_shared_drive__file" '.driveId' '')"
  @succeeds @defined "$__google__drive__permissions__on_shared_drive__drive"
}

: <<'FUN'
Fails when grant $2 on file $1 would open a shared-drive file to anyone
without the grant saying anyone_on_shared_drive, as the account in
options $3.
FUN
__google__drive__permissions__refuse_open_link() {
  @let "$2" __google__drive__permissions__refuse_open_link__ type anyone_on_shared_drive
  @defined "$__google__drive__permissions__refuse_open_link__anyone_on_shared_drive" || __google__drive__permissions__refuse_open_link__anyone_on_shared_drive=false
  if [ "$__google__drive__permissions__refuse_open_link__type" != anyone ]; then
    return 0
  fi
  if @is_true "$__google__drive__permissions__refuse_open_link__anyone_on_shared_drive"; then
    return 0
  fi
  __google__drive__permissions__refuse_open_link__shared="$(__google__drive__permissions__on_shared_drive "$1" "$3")" || return 1
  if @is_true "$__google__drive__permissions__refuse_open_link__shared"; then
    error "drive: $1 is on a shared drive; sharing it with anyone needs anyone_on_shared_drive in the grant"
    return 1
  fi
  @unlet __google__drive__permissions__refuse_open_link__ type anyone_on_shared_drive
}

: <<'FUN'
Prints struct $1 with option $3 of grant $2 at field $4, when the grant
gives it, and struct $1 as it is otherwise.
FUN
__google__drive__permissions__given() {
  __google__drive__permissions__given__value="$(@get "$2" ".$3" '')"
  if ! @defined "$__google__drive__permissions__given__value"; then
    printf '%s\n' "$1"
    return 0
  fi
  @set "$1" ".$4" "$__google__drive__permissions__given__value"
}

: <<'FUN'
Prints the permission Drive reads for grant $1: its type and role, and
the email or domain it is for.
FUN
__google__drive__permissions__body() {
  @let "$1" __google__drive__permissions__body__ type role
  __google__drive__permissions__body__permission="$(@obj '.type' "$__google__drive__permissions__body__type" '.role' "$__google__drive__permissions__body__role")"
  __google__drive__permissions__body__permission="$(__google__drive__permissions__given "$__google__drive__permissions__body__permission" "$1" email emailAddress)"
  __google__drive__permissions__given "$__google__drive__permissions__body__permission" "$1" domain domain
  @unlet __google__drive__permissions__body__ type role
}

: <<'FUN'
Prints the query a grant $1 sends, the fields $2 beside it: whether Drive
mails the person, when the grant says notify, and the message it carries,
when the grant gives one.
FUN
__google__drive__permissions__share_query() {
  __google__drive__permissions__share_query__query="$(@obj '.fields' "$2")"
  __google__drive__permissions__share_query__query="$(__google__drive__permissions__given "$__google__drive__permissions__share_query__query" "$1" notify sendNotificationEmail)"
  __google__drive__permissions__given "$__google__drive__permissions__share_query__query" "$1" message emailMessage
}

: <<'PUB_FUN'
Grants $2 on file $1 as the account in options $3 and prints the
permission. A grant names a type (user, group, domain or anyone) and a
role (reader, commenter, writer or fileOrganizer), with email for a user
or group and domain for a domain; notify says whether Drive mails the
person and message what it says.

    google__drive__share 1OtM "$(@obj '.type' user '.email' someone@example.com '.role' commenter '.notify' false)" "$opts"  ->  {"id":"0123…","type":"user","role":"commenter","emailAddress":"someone@example.com"}
PUB_FUN
google__drive__share() {
  __google__drive__permissions__refuse_open_link "$1" "$2" "$3" || return 1
  __google__drive__share__fields="$(__google__drive__permissions__fields "$3")"
  __google__drive__share__query="$(__google__drive__permissions__share_query "$2" "$__google__drive__share__fields")"
  __google__drive__share__body="$(__google__drive__permissions__body "$2")"
  google__post drive "files/$1/permissions" "$__google__drive__share__body" "$__google__drive__share__query" "$3"
}

: <<'PUB_FUN'
Changes permission $2 on file $1 to role $3 as the account in options $4
and prints it.

    google__drive__update_permission 1OtM 0123 writer "$opts"  ->  {"id":"0123…","type":"user","role":"writer",…}
PUB_FUN
google__drive__update_permission() {
  __google__drive__update_permission__fields="$(__google__drive__permissions__fields "$4")"
  google__patch drive "files/$1/permissions/$2" "$(@obj '.role' "$3")" "$(@obj '.fields' "$__google__drive__update_permission__fields")" "$4"
}

: <<'PUB_FUN'
Withdraws permission $2 from file $1 as the account in options $3; the
inverse of google__drive__share, and undone by sharing again.
PUB_FUN
google__drive__unshare() {
  google__delete drive "files/$1/permissions/$2" "$(@obj)" "$3"
}
