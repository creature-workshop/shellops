#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/self/lock.sh"

: <<'MODULE'
The release record: the fields the release job writes, latest and stable,
which live in the lock, .ops/lock (ADR 000049), and the version record as
a reader tells it: a commit whose message carries a trailer naming the
version it records. A record sits off the trunk, its parent a landing on
it (ADR 000044), and the trailer is how a reader tells a record from the
landing under it.

  releases__record__field latest   ->  0.66.0-dev.122
MODULE

: <<'PUB_FUN'
Prints the field <field> of the release record, latest or stable: from
the lock, and from the manifest.json of a repository that has not
converted and still carries the record there. Fails, saying so, when
neither records it.

  releases__record__field latest   ->  0.66.0-dev.122

args:
  $1  The field: latest or stable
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
Sets the field <field> of the release record, latest or stable, to
<value> in the lock.

  releases__record__set latest 0.66.0-dev.123

args:
  $1  The field: latest or stable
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
