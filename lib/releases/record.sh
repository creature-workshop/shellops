#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/ecosystems/api.sh" \
  "$SHELLOPS_DIR/lib/git/api.sh" \
  "$SHELLOPS_DIR/lib/git/commits.sh" \
  "$SHELLOPS_DIR/lib/git/remotes.sh" \
  "$SHELLOPS_DIR/lib/git/tags.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/releases/files.sh" \
  "$SHELLOPS_DIR/lib/self/lock/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
The release record: the fields the release job writes, latest and stable,
which live in the lock, .ops/lock, under release, the section this module
reads and writes (ADR 000049), and the version record as a reader tells
it: a commit whose message carries a trailer naming the
version it records. A record sits off the trunk, its parent a landing on
it (ADR 000044), and the trailer is how a reader tells a record from the
landing under it. An attempt writes one record per tier it earns
(releases__record__write) and publishes it with its tag in one atomic push
(releases__record__publish), so no record is ever on the trunk and a tier
is earned exactly when its tag exists.

As a value, a record is the struct {name, candidate, commit}: the name the
tag carries, the candidate on the trunk the record sits on, and the
record's own commit.

  releases__record__field latest   ->  0.66.0-dev.122
  releases__record__write 9a02... 0.67.0-6.rc
    ->  {"name": "0.67.0-6.rc", "candidate": "9a02...", "commit": "3f1c..."}
MODULE

# CONST: The section of the lock the record sits under.
__releases__record__SECTION='release'

: <<'PUB_FUN'
Prints the field <field> of the release record the lock of <root> carries,
latest or stable, and nothing when the repository has no lock or the lock
records no such field. Reads the lock alone; releases__record__field also
reads a manifest.json that still carries the record.

  releases__record__from_lock latest /repo   ->  0.66.0-dev.122

args:
  $1  The field: latest or stable
  $2  The repository's root; $PROJ when omitted
PUB_FUN
releases__record__from_lock() {
  @get "$(self__lock__get_section "$__releases__record__SECTION" "${2:-}")" ".$1" ''
}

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
  __releases__record__field__value="$(releases__record__from_lock "$1")" || return 1
  if @defined "$__releases__record__field__value"; then
    println "$__releases__record__field__value"
    return 0
  fi
  manifest__get "$1"
}

: <<'PUB_FUN'
Sets the field <field> of the release record, latest or stable, to
<value> in the lock of <root>, $PROJ when omitted, and writes it, keeping
everything else the lock holds.

  releases__record__set latest 0.66.0-dev.123
  releases__record__set latest 0.67.0-6.rc /tmp/record

args:
  $1  The field: latest or stable
  $2  The value
  $3  The repository's root; $PROJ when omitted
PUB_FUN
releases__record__set() {
  __releases__record__set__record="$(self__lock__get_section "$__releases__record__SECTION" "${3:-}")"
  __releases__record__set__record="$(@set "$__releases__record__set__record" ".$1" "$2")"
  self__lock__set_section "$__releases__record__SECTION" "$__releases__record__set__record" "${3:-}"
}

: <<'PUB_FUN'
Sets latest of the release record to <name>, and stable too when <name> is
a release version: only a release moves stable, so the record keeps the
last one cut and a prerelease never reaches it. In the lock of <root>,
$PROJ when omitted.

  releases__record__set_latest 1.2.0-rc.1          latest alone
  releases__record__set_latest 1.2.0 /tmp/record   latest and stable

args:
  $1  The name
  $2  The repository's root; $PROJ when omitted
PUB_FUN
releases__record__set_latest() {
  releases__record__set latest "$1" "${2:-}" || return 1
  if versions__is_release_version "$1"; then
    releases__record__set stable "$1" "${2:-}" || return 1
  fi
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
Prints the message a record of <name> carries: the release subject, then
the trailer a reader tells a record by.

  releases__record__message 1.2.0-rc.1  ->  chore: release 1.2.0-rc.1
                                            <blank line>
                                            Release-Record: 1.2.0-rc.1

Usage: releases__record__message <name>
PUB_FUN
releases__record__message() {
  printf 'chore: release %s\n\n%s\n' "$1" "$(releases__record__trailer "$1")"
}

: <<'PUB_FUN'
Writes the record of <name> off the candidate <candidate>: a commit whose
parent is the candidate and whose tree is the candidate's with the version
files (releases__release_files) set to <name>, its message carrying the
trailer, tagged <name> in this clone. Prints the record, the struct
{name, candidate, commit}. The checkout keeps the branch, index and working
tree it had: the record is built in a linked worktree of its own, removed
afterwards. Nothing is pushed; releases__record__publish does that. Fails
when the candidate resolves to no commit, a version file cannot be written,
or the tag's name is already held here.

  releases__record__write 9a02... 0.67.0-6.rc
    ->  {"name": "0.67.0-6.rc", "candidate": "9a02...", "commit": "3f1c..."}

args:
  $1  The candidate's commit
  $2  The record's name, the tag's name: a version and its tier with the
      counter, or the version alone at stable
PUB_FUN
releases__record__write() {
  __releases__record__write__candidate="$(git__commit_of "$1")" || return 1
  __releases__record__write__dir="$(mktemp -d)/record"
  git__worktree_checkout "$__releases__record__write__dir" "$__releases__record__write__candidate" || return 1
  if ! __releases__record__build "$__releases__record__write__dir" "$2"; then
    git__worktree_remove "$__releases__record__write__dir"
    return 1
  fi
  __releases__record__write__sha="$(git__worktree_head "$__releases__record__write__dir")"
  git__worktree_remove "$__releases__record__write__dir"
  git__tag_annotate "$2" "$__releases__record__write__sha" || return 1
  @obj \
    '.name' "$2" \
    '.candidate' "$__releases__record__write__candidate" \
    '.commit' "$__releases__record__write__sha"
}

: <<'FUN'
Builds the record of <name> in the worktree at <dir>, checked out at the
candidate: the version files written to <name>, staged, and committed with
the record's message, those files and nothing else.
FUN
__releases__record__build() {
  releases__record__set_latest "$2" "$1" || return 1
  __releases__record__sync_ecosystems "$1" "$2" || return 1
  git -C "$1" commit -q -m "$(releases__record__message "$2")"
}

: <<'FUN'
Writes <name> into the ecosystems' version files under <dir> and stages
every version file there, the lock included. The ecosystems read the project
they write to from PROJ and nothing else, so for the span of this call, in a
subshell, the project is <dir>.
FUN
__releases__record__sync_ecosystems() {
  (
    PROJ="$1"
    export PROJ
    ecosystems__sync_version "$2" || exit 1
    __releases__record__sync_ecosystems__files="$(releases__release_files)" || exit 1
    @apply git -C "$1" add -- "$__releases__record__sync_ecosystems__files"
  )
}

: <<'PUB_FUN'
Publishes the <record> to <remote>: its tag, and with it the record's
commit, which only the tag reaches, in one atomic push with the <writes>
given, each held to the commit the caller last read there, refused whole
when the remote already holds the tag or any write's ref has moved. Prints true when everything
landed, false when the remote refused, and fails when the remote could not
be asked, so a name another attempt took and a lost network never read the
same. The push for an attempt's top tier passes certified here, so the tier
is never earned without the branch following (ADR.4@global).

  releases__record__publish origin "$record"  ->  true
  releases__record__publish origin "$record" '[{"ref":"refs/heads/certified","expected":"7d68","commit":"3f1c"}]'  ->  true

args:
  $1  The remote
  $2  The record ({name, candidate, commit}), its tag held by this clone
  $3  Further writes to land with the tag, a struct array of {ref, expected,
      commit} as git__remotes__push_leased takes them; none when omitted
PUB_FUN
releases__record__publish() {
  __releases__record__publish__ref="refs/tags/$(@get "$2" '.name')"
  __releases__record__publish__tag="$(@obj \
    '.ref' "$__releases__record__publish__ref" \
    '.expected' '' \
    '.commit' "$__releases__record__publish__ref"
  )"
  __releases__record__publish__writes="$(@concat \
    "$(@arr "$__releases__record__publish__tag")" \
    "${3:-$(@arr)}"
  )"
  git__remotes__push_leased "$1" "$__releases__record__publish__writes"
}
