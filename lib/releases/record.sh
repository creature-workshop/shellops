#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/releases/files.sh"

: <<'DOC'
The version record as a reader finds it on the line. The release job's commit
carries a trailer naming the version it records, and a climb rewrites that
commit in place (ADR 000034); so a line is history plus at most one record
at its tip, and a reader that has to rebase onto the line, the queue's tick
above all, rebases onto the record's parent and treats a tip that differs
from a tested base in the release files alone as tested.
DOC

# The trailer the release job writes on a record, naming the version.
__releases_record__TRAILER="Release-Record"

: <<'DOC'
Prints the trailer a record of <version> carries, the line the release
commit's message ends with.

  release_record_trailer 1.2.0-rc.1  ->  Release-Record: 1.2.0-rc.1

Usage: release_record_trailer <version>
DOC
release_record_trailer() {
  printf '%s: %s\n' "$__releases_record__TRAILER" "$1"
}

: <<'DOC'
Prints the version the record at <ref> carries, and nothing when <ref> is no
record: a commit whose message carries no such trailer. Non-zero when <ref>
resolves to no commit.

  release_record_at main  ->  1.2.0-rc.1
  release_record_at main  ->  (nothing, for a merge at the tip)

Usage: release_record_at <ref>
DOC
release_record_at() {
  git_commit_trailer "$1" "$__releases_record__TRAILER"
}

: <<'DOC'
Prints the commit a merge request rebases onto when the line stands at
<ref>: the record's parent when <ref> is a record, since the record is the
release job's to rewrite and its parent is the last merge; <ref>'s own
commit otherwise. Non-zero when <ref> resolves to no commit.

  release_base_of main  ->  7d681d79...   (the merge under the record)

Usage: release_base_of <ref>
DOC
release_base_of() {
  __release_base_of__record="$(release_record_at "$1")" || return 1
  if ! @defined "$__release_base_of__record"; then
    git_commit_of "$1"
    return
  fi

  git_parent_of "$1"
}

: <<'DOC'
Prints true when <ref_a> and <ref_b> hold the same files outside the release
files, so a base tested at one is tested at the other, and false otherwise.
Non-zero when either ref resolves to none.

  release_files_only_drift 1.2.0-beta.1 main  ->  true

Usage: release_files_only_drift <ref_a> <ref_b>
DOC
release_files_only_drift() {
  __release_files_only_drift__files="$(release_files)" || return 1

  git_trees_match_outside "$1" "$2" "$__release_files_only_drift__files"
}
