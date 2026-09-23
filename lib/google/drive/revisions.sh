#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive revisions: the history a file keeps once it is updated in place,
listed, read, kept, and a past version exported.

Every google__drive__update_file_content adds a revision, newest last in the
listing. Google purges a binary file's unkept revisions thirty days after
newer content arrives, and keepForever holds one back; a Google type
keeps its history on its own, and answers a keep without the field. A
past version of a Google type has no bytes of its own either, so it is
read through the revision's export links, one per format the file takes.

There is no delete, on purpose: a deleted revision is gone for good, with
no trash to recover it from, so the verb stays absent rather than under a
name that lies.
FRAGMENT

__google__drive__revisions__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'FUN'
Prints the fields a revision verb asks for as the account in options $1:
the ones the options name, else the ones revision.fields names.
FUN
__google__drive__revisions__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__revisions__DIR/revision.fields")"
}

: <<'PUB_FUN'
Prints the revisions of file $1 as the account in options $2, every page
joined, oldest first.

    google__drive__list_revisions 1OtM "$opts"  ->  [{"id":"1","modifiedTime":"2026-09-02T…","lastModifyingUser":{…},"keepForever":false,…},…]
PUB_FUN
google__drive__list_revisions() {
  __google__drive__list_revisions__fields="$(__google__drive__revisions__fields "$2")"
  __google__drive__list_revisions__query="$(@obj '.fields' "$__google__drive__list_revisions__fields")"
  google__paginate drive "files/$1/revisions" "$__google__drive__list_revisions__query" revisions "$2"
}

: <<'PUB_FUN'
Prints revision $2 of file $1 as the account in options $3.

    google__drive__get_revision 1OtM 3 "$opts"  ->  {"id":"3","modifiedTime":"2026-09-09T…","keepForever":false,…}
PUB_FUN
google__drive__get_revision() {
  __google__drive__get_revision__fields="$(__google__drive__revisions__fields "$3")"
  __google__drive__get_revision__query="$(@obj '.fields' "$__google__drive__get_revision__fields")"
  google__get drive "files/$1/revisions/$2" "$__google__drive__get_revision__query" "$3"
}

: <<'PUB_FUN'
Keeps revision $2 of binary file $1 past the thirty days Google would
purge it after, as the account in options $3, and prints the revision.
Google holds at most two hundred revisions of one file this way.

    google__drive__keep_revision 1Pdf 3 "$opts"  ->  {"id":"3","keepForever":true,…}
PUB_FUN
google__drive__keep_revision() {
  __google__drive__keep_revision__fields="$(__google__drive__revisions__fields "$3")"
  __google__drive__keep_revision__query="$(@obj '.fields' "$__google__drive__keep_revision__fields")"
  __google__drive__keep_revision__body="$(@obj '.keepForever' true)"
  google__patch drive "files/$1/revisions/$2" "$__google__drive__keep_revision__body" "$__google__drive__keep_revision__query" "$3"
}

: <<'FUN'
Prints the export link revision $2 of file $1 offers for format $3 as
the account in options $4, or nothing when the revision takes no such
format.
FUN
__google__drive__revisions__export_link() {
  __google__drive__revisions__export_link__opts="$(@set "$4" '.fields' exportLinks)"
  __google__drive__revisions__export_link__revision="$(google__drive__get_revision "$1" "$2" "$__google__drive__revisions__export_link__opts")" || return 1
  @jq "$__google__drive__revisions__DIR/revision_link.jq" "$__google__drive__revisions__export_link__revision" -r --arg mime "$3"
}

: <<'PUB_FUN'
Exports revision $2 of Google-type file $1 as $3 (text/csv or the xlsx
type) to path $4 as the account in options $5: how a tracker is compared
against last week's. A format the revision does not take is refused
before any download.

    google__drive__export_revision 1OtM 3 text/csv week_ago.csv "$opts"
PUB_FUN
google__drive__export_revision() {
  __google__drive__export_revision__link="$(__google__drive__revisions__export_link "$1" "$2" "$3" "$5")" || return 1
  if ! @defined "$__google__drive__export_revision__link"; then
    error "drive: revision $2 of $1 exports to nothing as $3"
    return 1
  fi
  google__download_link "$__google__drive__export_revision__link" "$4" "$5"
}
