#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/releases/files.sh" \
  "$SHELLOPS_DIR/lib/self/lock.sh"

: <<'MODULE'
The release record: the fields the release job writes, latest, stable and
releases, which live in the lock, .ops/lock (ADR 000049), and the version
record as a reader finds it on the line. The release job's commit carries
a trailer naming the version it records, and a climb rewrites that commit
in place (ADR 000034); so a line is history plus at most one record at its
tip, and a reader that has to rebase onto the line rebases onto the
record's parent and treats a tip that differs from a tested base in the
release files alone as tested.

  releases__record__field latest   ->  0.66.0-dev.122
MODULE

: <<'PUB_FUN'
Prints the field <field> of the release record, latest, stable or
releases: from the lock, and from the manifest.json of a repository that
has not converted and still carries the record there. Fails, saying so,
when neither records it.

  releases__record__field latest   ->  0.66.0-dev.122

args:
  $1  The field: latest, stable or releases
PUB_FUN
releases__record__field() {
  __releases__record__field__value="$(self__lock__record "$1")" || return 1
  if @defined "$__releases__record__field__value"; then
    println "$__releases__record__field__value"
    return 0
  fi
  manifest__get "$1"
}

: <<'PUB_FUN'
Sets the field <field> of the release record, latest, stable or releases,
to <value> in the lock.

  releases__record__set latest 0.66.0-dev.123

args:
  $1  The field: latest, stable or releases
  $2  The value
PUB_FUN
releases__record__set() {
  self__lock__set_record "$1" "$2"
}

# The trailer the release job writes on a record, naming the version.
__releases__record__TRAILER="Release-Record"

: <<'PUB_FUN'
Prints the trailer a record of <version> carries, the line the release
commit's message ends with.

  releases__record__trailer 1.2.0-rc.1  ->  Release-Record: 1.2.0-rc.1

Usage: releases__record__trailer <version>
PUB_FUN
releases__record__trailer() {
  printf '%s: %s\n' "$__releases__record__TRAILER" "$1"
}

: <<'PUB_FUN'
Prints the version the record at <ref> carries, and nothing when <ref> is no
record: a commit whose message carries no such trailer. Non-zero when <ref>
resolves to no commit.

  releases__record__at main  ->  1.2.0-rc.1
  releases__record__at main  ->  (nothing, for a merge at the tip)

Usage: releases__record__at <ref>
PUB_FUN
releases__record__at() {
  git__commits__trailer "$1" "$__releases__record__TRAILER"
}

: <<'PUB_FUN'
Prints the commit a merge request rebases onto when the line stands at
<ref>: the record's parent when <ref> is a record, since the record is the
release job's to rewrite and its parent is the last merge; <ref>'s own
commit otherwise. Non-zero when <ref> resolves to no commit.

  releases__record__base_of main  ->  7d681d79...   (the merge under the record)

Usage: releases__record__base_of <ref>
PUB_FUN
releases__record__base_of() {
  __releases__record__base_of__record="$(releases__record__at "$1")" || return 1
  if ! @defined "$__releases__record__base_of__record"; then
    git__commit_of "$1"
    return
  fi

  git__commits__parent_of "$1"
}

: <<'PUB_FUN'
Prints true when <ref_a> and <ref_b> hold the same files outside the release
files, so a base tested at one is tested at the other, and false otherwise.
Non-zero when either ref resolves to none.

  releases__record__files_only_drift 1.2.0-beta.1 main  ->  true

Usage: releases__record__files_only_drift <ref_a> <ref_b>
PUB_FUN
releases__record__files_only_drift() {
  __releases__record__files_only_drift__files="$(releases__release_files)" || return 1

  git__trees_match_outside "$1" "$2" "$__releases__record__files_only_drift__files"
}
