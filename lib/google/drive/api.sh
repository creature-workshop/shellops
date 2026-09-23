#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
Drive files: create, read, update in place, update metadata, trash.

A file keeps its id and URL through google__drive__update_file_content, so a tracker
edited from a shell keeps every comment thread and every link that points
at it. Metadata is Google's File resource as a struct (name, parents,
mimeType, description, trashed): a caller passes the fields it sets and
reads the fields it asks for. Uploads go as multipart or media bodies of
5 MB or less, the ceiling Google puts on a single request.

There is no permanent delete, on purpose. The service account is a Content
manager on the shared drive, a role Google refuses that call, so an agent
can only trash and a human Manager empties the trash. Promoting the
account is a separate decision with its own caution; until then the verb
stays absent rather than aliased to trash under a name that lies.
MODULE

__google__drive__DIR="$SHELLOPS_DIR/lib/google/drive"
__google__drive__BOUNDARY="shellops_google_drive_multipart"

# shellcheck disable=SC2034  # the mimeType a caller converts an upload to
DRIVE_SPREADSHEET_MIME="application/vnd.google-apps.spreadsheet"

: <<'FUN'
The content types Drive is told for a local file, by extension; anything
else uploads as application/octet-stream.
FUN
__google__drive__content_types() {
  @obj \
    '.csv' 'text/csv' \
    '.tsv' 'text/tab-separated-values' \
    '.json' 'application/json' \
    '.txt' 'text/plain' \
    '.md' 'text/markdown' \
    '.html' 'text/html' \
    '.pdf' 'application/pdf' \
    '.png' 'image/png' \
    '.jpg' 'image/jpeg' \
    '.jpeg' 'image/jpeg' \
    '.xlsx' 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' \
    '.docx' 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
}

: <<'PUB_FUN'
Prints the content type Drive is told for local file $1, from its
extension.

    google__drive__content_type job_targets.csv  ->  text/csv
PUB_FUN
google__drive__content_type() {
  __google__drive__content_type__name="$(basename "$1")"
  __google__drive__content_type__extension="${__google__drive__content_type__name##*.}"
  if [ "$__google__drive__content_type__extension" = "$__google__drive__content_type__name" ]; then
    printf 'application/octet-stream\n'
    return 0
  fi
  __google__drive__content_type__key="$(printf '%s' "$__google__drive__content_type__extension" | tr '[:upper:]' '[:lower:]')"
  @get "$(__google__drive__content_types)" ".$__google__drive__content_type__key" 'application/octet-stream'
}

: <<'FUN'
Writes the multipart/related body Drive reads for a create: metadata $1 as
JSON, then the bytes of file $2 typed as $3, each part behind the boundary.
Prints the path of the temp file holding it; the caller removes it.
FUN
__google__drive__multipart() {
  __google__drive__multipart__file="$(mktemp)"
  {
    printf -- '--%s\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n%s\r\n' "$__google__drive__BOUNDARY" "$(@compact "$1")"
    printf -- '--%s\r\nContent-Type: %s\r\n\r\n' "$__google__drive__BOUNDARY" "$3"
    cat "$2"
    printf '\r\n--%s--\r\n' "$__google__drive__BOUNDARY"
  } > "$__google__drive__multipart__file"
  printf '%s\n' "$__google__drive__multipart__file"
}

: <<'FUN'
The fields mask a call answers with: options $1's .fields when set, else
the ones file.fields names.
FUN
__google__drive__fields() {
  @get "$1" '.fields' "$(google__fields "$__google__drive__DIR/file.fields")"
}

: <<'PUB_FUN'
Uploads local file $1 as a new Drive file described by metadata $2 (name,
parents, and mimeType to convert into a Google type) as the account in
options $3, and prints the file. A name absent from the metadata is the
local file's.

    google__drive__create_file job_targets.csv "$(@obj '.parents' "$(@arr "$folder")" '.mimeType' "$DRIVE_SPREADSHEET_MIME")" "$opts"  ->  {"id":"1OtM…","name":"job_targets.csv","mimeType":"application/vnd.google-apps.spreadsheet",…}
PUB_FUN
google__drive__create_file() {
  __google__drive__create_file__metadata="$2"
  __google__drive__create_file__name="$(@get "$__google__drive__create_file__metadata" '.name' '')"
  if ! @defined "$__google__drive__create_file__name"; then
    __google__drive__create_file__name="$(basename "$1")"
    __google__drive__create_file__metadata="$(@set "$__google__drive__create_file__metadata" '.name' "$__google__drive__create_file__name")"
  fi
  __google__drive__create_file__type="$(google__drive__content_type "$1")"
  __google__drive__create_file__body="$(__google__drive__multipart "$__google__drive__create_file__metadata" "$1" "$__google__drive__create_file__type")"
  __google__drive__create_file__fields="$(__google__drive__fields "$3")"
  __google__drive__create_file__request="$(google__new_google_request POST upload files)"
  __google__drive__create_file__request="$(@set "$__google__drive__create_file__request" \
    '.query.uploadType' 'multipart' \
    '.query.fields' "$__google__drive__create_file__fields" \
    '.content_type' "multipart/related; boundary=$__google__drive__BOUNDARY"
  )"
  __google__drive__create_file__status=0
  google__upload "$__google__drive__create_file__request" "$__google__drive__create_file__body" "$3" || __google__drive__create_file__status=$?
  rm -f "$__google__drive__create_file__body"
  return "$__google__drive__create_file__status"
}

: <<'PUB_FUN'
Creates a Google-type file named $1 of type $2 (a Sheet, a Doc) under
parent $3 as the account in options $4, and prints it. A Google type has
no bytes to upload, so this is one metadata request; a file with bytes
goes through google__drive__create_file.

    google__drive__create_native "Pipeline Outreach (BIZ-18)" "$DRIVE_SPREADSHEET_MIME" "$folder" "$opts"  ->  {"id":"19wK…","name":"Pipeline Outreach (BIZ-18)","mimeType":"application/vnd.google-apps.spreadsheet",…}
PUB_FUN
google__drive__create_native() {
  __google__drive__create_native__fields="$(__google__drive__fields "$4")"
  __google__drive__create_native__query="$(@obj '.fields' "$__google__drive__create_native__fields")"
  __google__drive__create_native__parents="$(@arr "$3")"
  __google__drive__create_native__body="$(@obj '.name' "$1" '.mimeType' "$2" '.parents' "$__google__drive__create_native__parents")"
  google__post drive files "$__google__drive__create_native__body" "$__google__drive__create_native__query" "$4"
}

: <<'PUB_FUN'
Prints the metadata of file $1 as the account in options $2, the fields
the options ask for.

    google__drive__get_file 1OtM "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)","mimeType":"application/vnd.google-apps.spreadsheet",…}
PUB_FUN
google__drive__get_file() {
  __google__drive__get_file__fields="$(__google__drive__fields "$2")"
  __google__drive__get_file__query="$(@obj '.fields' "$__google__drive__get_file__fields")"
  google__get drive "files/$1" "$__google__drive__get_file__query" "$2"
}

: <<'PUB_FUN'
Downloads the bytes of file $1 to path $2 as the account in options $3.
Only a file with content downloads; a Google type is exported instead.
PUB_FUN
google__drive__download_file() {
  __google__drive__download_file__request="$(google__new_google_request GET drive "files/$1")"
  __google__drive__download_file__request="$(@set "$__google__drive__download_file__request" '.query.alt' 'media')"
  google__download "$__google__drive__download_file__request" "$2" "$3"
}

: <<'PUB_FUN'
Replaces the content of file $1 with local file $2 as the account in
options $3, keeping the id and the URL, and prints the file. A CSV sent to
a Sheet replaces its first tab.

    google__drive__update_file_content 1OtM job_targets.csv "$opts"  ->  {"id":"1OtM…","modifiedTime":"2026-09-09T…","webViewLink":"https://docs.google.com/…",…}
PUB_FUN
google__drive__update_file_content() {
  __google__drive__update_file_content__fields="$(__google__drive__fields "$3")"
  __google__drive__update_file_content__type="$(google__drive__content_type "$2")"
  __google__drive__update_file_content__request="$(google__new_google_request PATCH upload "files/$1")"
  __google__drive__update_file_content__request="$(@set "$__google__drive__update_file_content__request" \
    '.query.uploadType' 'media' \
    '.query.fields' "$__google__drive__update_file_content__fields" \
    '.content_type' "$__google__drive__update_file_content__type"
  )"
  google__upload "$__google__drive__update_file_content__request" "$2" "$3"
}

: <<'PUB_FUN'
Updates the metadata of file $1 from patch $2 as the account in options $3
and prints the file. A patch is the File resource's writable fields (name,
description, mimeType, trashed) plus addParents and removeParents, which
move the file and travel as parameters rather than in the body.

    google__drive__update_file 1OtM "$(@obj '.name' 'Job Targets (BIZ-29)' '.addParents' "$folder" '.removeParents' "$old")" "$opts"
PUB_FUN
google__drive__update_file() {
  __google__drive__update_file__fields="$(__google__drive__fields "$3")"
  __google__drive__update_file__query="$(@obj '.fields' "$__google__drive__update_file__fields")"
  __google__drive__update_file__query="$(__google__drive__lift_parents "$__google__drive__update_file__query" "$2" addParents)"
  __google__drive__update_file__query="$(__google__drive__lift_parents "$__google__drive__update_file__query" "$2" removeParents)"
  __google__drive__update_file__body="$(@jq "$__google__drive__DIR/without_parents.jq" "$2")"
  google__patch drive "files/$1" "$__google__drive__update_file__body" "$__google__drive__update_file__query" "$3"
}

: <<'FUN'
Prints query $1 with the parents key $3 of patch $2 copied in when the
patch sets it, since Drive reads addParents and removeParents as
parameters.
FUN
__google__drive__lift_parents() {
  __google__drive__lift_parents__value="$(@get "$2" ".$3" '')"
  if @defined "$__google__drive__lift_parents__value"; then
    @set "$1" ".$3" "$__google__drive__lift_parents__value"
  else
    printf '%s\n' "$1"
  fi
}

: <<'PUB_FUN'
Moves file $1 to the trash as the account in options $2, where anyone
with access can restore it for thirty days; the one removal an agent
makes.
PUB_FUN
google__drive__trash_file() {
  google__drive__update_file "$1" "$(@obj '.trashed' true)" "$2"
}

: <<'PUB_FUN'
Brings file $1 back from the trash as the account in options $2, the
inverse of google__drive__trash_file.
PUB_FUN
google__drive__restore_file() {
  google__drive__update_file "$1" "$(@obj '.trashed' false)" "$2"
}
