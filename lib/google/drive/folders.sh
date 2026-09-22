#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/search.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive folders: created, listed, renamed, moved and trashed, found or made
by name under a parent, and a path walked from a shared drive's root to
the id at its end.

A folder is a file of the folder type, so it is read, renamed, moved and
trashed the way a file is; what is its own is the listing of its
children and the walk. A path names one file per segment under the one
before, starting at the drive, whose id is also its root folder's, and
the walk fails on a segment that names nothing or two things rather than
pick one. There is no delete here, as there is none for a file.
FRAGMENT

__google__drive__folders__DIR="$SHELLOPS_DIR/lib/google/drive"

# shellcheck disable=SC2034  # the mimeType a folder is created as, and searched by
DRIVE_FOLDER_MIME="application/vnd.google-apps.folder"

: <<'FUN'
The fields mask a folder verb answers with: options $1's .fields when
set, else the ones file.fields names.
FUN
__google__drive__folders__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__folders__DIR/file.fields")"
}

: <<'PUB_FUN'
Creates a folder named $1 under parent $2 as the account in options $3
and prints it.

    google__drive__create_folder "2026 Q4" 1M3D "$opts"  ->  {"id":"1Fld…","name":"2026 Q4","mimeType":"application/vnd.google-apps.folder",…}
PUB_FUN
google__drive__create_folder() {
  __google__drive__create_folder__fields="$(__google__drive__folders__fields "$3")"
  __google__drive__create_folder__body="$(@obj \
    '.name' "$1" \
    '.mimeType' "$DRIVE_FOLDER_MIME" \
    '.parents' "$(@arr "$2")"
  )"
  google__post drive files "$__google__drive__create_folder__body" "$(@obj '.fields' "$__google__drive__create_folder__fields")" "$3"
}

: <<'PUB_FUN'
Prints the files and folders directly under folder $1 as the account in
options $2, trashed ones left out.

    google__drive__list_children 1M3D "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)",…},…]
PUB_FUN
google__drive__list_children() {
  google__drive__search "$(@obj '.parent' "$1")" "$2"
}

: <<'PUB_FUN'
Renames folder $1 to $2 as the account in options $3 and prints it.
PUB_FUN
google__drive__rename_folder() {
  google__drive__update_file "$1" "$(@obj '.name' "$2")" "$3"
}

: <<'PUB_FUN'
Moves folder $1 under parent $2 as the account in options $3, out of the
parent it is under now, and prints it.
PUB_FUN
google__drive__move_folder() {
  __google__drive__move_folder__folder="$(google__drive__get_file "$1" "$(@set "$3" '.fields' 'id,parents')")" || return 1
  __google__drive__move_folder__parents="$(@get "$__google__drive__move_folder__folder" '.parents' "$(@arr)")"
  __google__drive__move_folder__from="$(@first "$__google__drive__move_folder__parents")"
  __google__drive__move_folder__patch="$(@obj '.addParents' "$2" '.removeParents' "$__google__drive__move_folder__from")"
  google__drive__update_file "$1" "$__google__drive__move_folder__patch" "$3"
}

: <<'PUB_FUN'
Moves folder $1 to the trash as the account in options $2, with
everything under it; google__drive__restore_file brings it back.
PUB_FUN
google__drive__trash_folder() {
  google__drive__trash_file "$1" "$2"
}

: <<'PUB_FUN'
Prints the id of the folder named $2 under parent $1 as the account in
options $3, creating it when there is none, so a caller placing files
never branches on whether the folder exists; two folders of the name
are refused.

    google__drive__ensure_folder 1M3D "2026 Q4" "$opts"  ->  1Fld…
PUB_FUN
google__drive__ensure_folder() {
  __google__drive__ensure_folder__criteria="$(@obj '.name' "$2" '.parent' "$1" '.mime_type' "$DRIVE_FOLDER_MIME")"
  __google__drive__ensure_folder__found="$(google__drive__search "$__google__drive__ensure_folder__criteria" "$3")" || return 1
  __google__drive__ensure_folder__count="$(@len "$__google__drive__ensure_folder__found")"
  if [ "$__google__drive__ensure_folder__count" -gt 1 ]; then
    error "drive: $__google__drive__ensure_folder__count folders named '$2' under $1; expected one"
    return 1
  fi
  if [ "$__google__drive__ensure_folder__count" -eq 1 ]; then
    @get "$(@first "$__google__drive__ensure_folder__found")" '.id'
    return 0
  fi
  __google__drive__ensure_folder__created="$(google__drive__create_folder "$2" "$1" "$3")" || return 1
  @get "$__google__drive__ensure_folder__created" '.id'
}

: <<'FUN'
Prints the id of the one file or folder named $2 under parent $1 on
shared drive $3 as the account in options $4, or fails naming the segment
when none or several carry the name.
FUN
__google__drive__folders__step() {
  __google__drive__folders__step__criteria="$(@obj '.name' "$2" '.parent' "$1" '.drive_id' "$3")"
  __google__drive__folders__step__found="$(google__drive__find_one "$__google__drive__folders__step__criteria" "$4")" || return 1
  @get "$__google__drive__folders__step__found" '.id'
}

: <<'PUB_FUN'
Prints the id at the end of path $2, segments separated by slashes,
walked from the root of shared drive $1 as the account in options $3,
one lookup per segment; an empty path is the root itself.

    google__drive__resolve_path 0ADTr "business-development/Job Targets (BIZ-29)" "$opts"  ->  1OtM…
PUB_FUN
google__drive__resolve_path() {
  __google__drive__resolve_path__at="$1"
  __google__drive__resolve_path__rest="$2"
  while @defined "$__google__drive__resolve_path__rest"; do
    case "$__google__drive__resolve_path__rest" in
      */*)
        __google__drive__resolve_path__segment="${__google__drive__resolve_path__rest%%/*}"
        __google__drive__resolve_path__rest="${__google__drive__resolve_path__rest#*/}"
        ;;
      *)
        __google__drive__resolve_path__segment="$__google__drive__resolve_path__rest"
        __google__drive__resolve_path__rest=""
        ;;
    esac
    __google__drive__resolve_path__at="$(__google__drive__folders__step "$__google__drive__resolve_path__at" "$__google__drive__resolve_path__segment" "$1" "$3")" || return 1
  done
  printf '%s\n' "$__google__drive__resolve_path__at"
}
