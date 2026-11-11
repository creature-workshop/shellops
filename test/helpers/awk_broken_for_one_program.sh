#!/bin/sh
# An awk for a test to put first on PATH. It exits with status 3 when one
# of its arguments is the program file that BROKEN_AWK_PROGRAM names, and
# runs the awk at REAL_AWK with the same arguments otherwise.

for argument in "$@"; do
  case "$argument" in
    */"$BROKEN_AWK_PROGRAM") exit 3 ;;
  esac
done
exec "$REAL_AWK" "$@"
