#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/google/drive/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive export: a Google-type file (a Doc, a Sheet, Slides) rendered as a
real file format. A Google type has no bytes of its own, so files.export
renders it; a file with bytes (a PDF the documents pipeline pushed)
downloads through google__drive__download_file instead, and the export listing
says which a file takes, so a caller never guesses.

Google caps an export at 10 MB. A refusal names Google's reason; past
the cap it says to read a Sheet through the range verbs instead.
FRAGMENT

__google__drive__export__DIR="$SHELLOPS_DIR/lib/google/drive"
__google__drive__export__CAP="10 MB"
__google__drive__export__CAP_REASON="exportSizeLimitExceeded"

# shellcheck disable=SC2034  # the MIME type an export as PDF asks for
DRIVE_PDF_MIME="application/pdf"

: <<'PUB_FUN'
Prints the MIME types file $1 exports to as the account in options $2,
from the file's export links; a file with bytes of its own exports to
nothing.

    google__drive__export_formats 1OtM "$opts"  ->  ["application/pdf","text/csv",…]
PUB_FUN
google__drive__export_formats() {
  __google__drive__export_formats__opts="$(@set "$2" '.fields' exportLinks)"
  __google__drive__export_formats__file="$(google__drive__get_file "$1" "$__google__drive__export_formats__opts")" || return 1
  @jq "$__google__drive__export__DIR/export_formats.jq" "$__google__drive__export_formats__file" -c
}

: <<'FUN'
Prints why an export of file $1 as $2 was refused, as the account in
options $3. A download carries no error envelope, so this asks for the
export once more as a request whose refusal does, and reads Google's
reason out of it; prints nothing when that request goes through.

    __google__drive__export__reason 1OtM text/csv "$opts"  ->  exportSizeLimitExceeded
FUN
__google__drive__export__reason() {
  __google__drive__export__reason__query="$(@obj '.mimeType' "$2")"
  if google__get drive "files/$1/export" "$__google__drive__export__reason__query" "$3" > /dev/null 2>&1; then
    return 0
  fi
  __google__drive__export__reason__envelope="$(http__last_body)"
  @jq "$__google__drive__export__DIR/export_reason.jq" "$__google__drive__export__reason__envelope" -r
}

: <<'FUN'
Reports the refusal of an export of file $1 as $2 for reason $3: the
cap, with what to do instead, or the reason as Google gave it.
FUN
__google__drive__export__refuse() {
  if [ "$3" = "$__google__drive__export__CAP_REASON" ]; then
    error "drive: $1 as $2 is past Google's $__google__drive__export__CAP export cap; read a Sheet through the range verbs instead"
  else
    error "drive: export of $1 as $2 refused: ${3:-no reason given}"
  fi
}

: <<'PUB_FUN'
Exports Google-type file $1 as $2 (text/csv, application/pdf, or the xlsx
type) to path $3 as the account in options $4. A refusal names its
reason; past Google's 10 MB cap it says to read a Sheet through the range
verbs instead.

    google__drive__export_file 1OtM text/csv job_targets.csv "$opts"
PUB_FUN
google__drive__export_file() {
  __google__drive__export_file__request="$(google__new_google_request GET drive "files/$1/export")"
  __google__drive__export_file__request="$(@set "$__google__drive__export_file__request" '.query.mimeType' "$2")"
  if google__download "$__google__drive__export_file__request" "$3" "$4"; then
    return 0
  fi
  __google__drive__export_file__reason="$(__google__drive__export__reason "$1" "$2" "$4")"
  __google__drive__export__refuse "$1" "$2" "$__google__drive__export_file__reason"
  return 1
}

: <<'PUB_FUN'
Exports Google-type file $1 to path $2 as the account in options $3 as
the PDF that gets sent: the proposal or one-pager a Doc holds.

    google__drive__export_pdf 1Doc proposal.pdf "$opts"
PUB_FUN
google__drive__export_pdf() {
  google__drive__export_file "$1" "$DRIVE_PDF_MIME" "$2" "$3"
}
