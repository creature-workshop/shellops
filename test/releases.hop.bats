#!/usr/bin/env bats
# Covers lib/releases/hop.sh: the rung a tag's own pipeline climbs with no
# merge request. The hop below auto-promote-until, proven and minted; the stop
# at the key, naming the rung, the commit and the command that opens the
# reviewed hop; the clean version that has nothing above it; the red candidate;
# the release line that moved off the tag; the hop another run already minted;
# the version no tag records; and the record push a merge landed before. The
# manifest, the tags, the candidate proof and the record-and-push seams are
# recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/hop.sh"

  # The hop runs as the tag pipeline does: the release line named, the
  # checkout standing at the tag.
  export CI_DEFAULT_BRANCH="main"

  # What the repository declares, and what its tags record: "<version>:<commit>"
  # pairs, which tag_for_version and git_commit_of read back.
  KEY="rc"
  CHANNEL="dev"
  TAGS="1.2.0-beta.1:aaa111"
  LINE_TIP="aaa111"
  CANDIDATE="green"
  RECORD_PUSH="accepted"

  manifest_present() { @true; }
  manifest_get() {
    case "$1" in
      default_channel) printf '%s\n' "$CHANNEL" ;;
    esac
  }

  # The key's readers, as lib/bump/auto_promote.sh answers them: the key as
  # declared, and a rung the pipeline owns when it ranks at or below the key.
  auto_promote_until() { printf '%s\n' "$KEY"; }
  rung_is_automatic() {
    local rung key
    rung="$(rung_rank "$1")"
    key="$(rung_rank "$KEY")"
    if [ -n "$rung" ] && [ -n "$key" ] && [ "$rung" -le "$key" ]; then
      @true
    else
      @false
    fi
  }

  tag_for_version() { tag_recording "$1"; }
  git_commit_of() {
    if [ "$1" = FETCH_HEAD ]; then
      printf '%s\n' "$LINE_TIP"
      return 0
    fi
    commit_of_tag "$1"
  }
  git() {
    case "$1" in
      fetch) return 0 ;;
      *) command git "$@" ;;
    esac
  }

  STEPS="$BATS_TEST_TMPDIR/steps"
  : > "$STEPS"
  release_candidate() {
    printf 'candidate %s %s\n' "$1" "$2" >> "$STEPS"
    [ "$CANDIDATE" = green ]
  }
  cut_fresh_release() { printf 'record %s\n' "$1" >> "$STEPS"; }
  push_release_commit() {
    printf 'push-record\n' >> "$STEPS"
    [ "$RECORD_PUSH" = accepted ]
  }
  push_release_tag() { printf 'push-tag %s\n' "$1" >> "$STEPS"; }
}

# Where a rung stands on the ladder, dev at 0 up to stable at 4, and nothing
# for false or a word the ladder does not rank.
rung_rank() {
  case "$1" in
    dev) printf '0\n' ;;
    alpha) printf '1\n' ;;
    beta) printf '2\n' ;;
    rc) printf '3\n' ;;
    stable) printf '4\n' ;;
  esac
}

# The tag recording <version>, bare as this repository writes them, and
# nothing when none does.
tag_recording() {
  for __entry in $TAGS; do
    case "$__entry" in
      "$1:"*) printf '%s\n' "$1" ; return 0 ;;
    esac
  done
}

# The commit the tag <tag> stands on; non-zero when no tag records it.
commit_of_tag() {
  for __entry in $TAGS; do
    case "$__entry" in
      "$1:"*) printf '%s\n' "${__entry#*:}" ; return 0 ;;
    esac
  done

  return 1
}

@test "release_hop: a rung below the key is proven and minted" {
  run release_hop 1.2.0-beta.1
  assert_success
  assert_output --partial "Minted 1.2.0-rc.1"
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-rc.1
record 1.2.0-rc.1
push-record
push-tag 1.2.0-rc.1"
}

@test "release_hop: the rung above the key is a person's, and the log says how to open it" {
  TAGS="1.2.0-rc.1:aaa111"

  run release_hop 1.2.0-rc.1
  assert_success
  assert_output --partial "The stable rung is a person's"
  assert_output --partial "auto-promote-until names rc"
  assert_output --partial "aaa111 is the commit it would carry"
  assert_output --partial "ops promote --release"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a key below rc points at the --up merge request" {
  KEY="dev"
  TAGS="1.2.0-dev.1:aaa111"

  run release_hop 1.2.0-dev.1
  assert_success
  assert_output --partial "The alpha rung is a person's"
  assert_output --partial "ops promote --up"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a clean version stands on the ladder's top rung" {
  TAGS="1.2.0:aaa111"

  run release_hop 1.2.0
  assert_success
  assert_output --partial "stands on the ladder's top rung"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a red candidate mints nothing" {
  CANDIDATE="red"

  run release_hop 1.2.0-beta.1
  assert_failure
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-rc.1"
}

@test "release_hop: a release line that moved off the tag is left alone" {
  LINE_TIP="bbb222"

  run release_hop 1.2.0-beta.1
  assert_success
  assert_output --partial "main stands at bbb222, no longer at the aaa111 this tag was cut from"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a hop another run minted is nothing to add to" {
  TAGS="1.2.0-beta.1:aaa111 1.2.0-rc.1:ccc333"

  run release_hop 1.2.0-beta.1
  assert_success
  assert_output --partial "1.2.0-rc.1 is already tagged"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a version no tag records has no commit to hop from" {
  TAGS=""

  run release_hop 1.2.0-beta.1
  assert_failure
  assert_output --partial "no tag records 1.2.0-beta.1"
  assert_equal "$(cat "$STEPS")" ""
}

@test "release_hop: a record push a merge landed before leaves no tag behind" {
  RECORD_PUSH="rejected"

  run release_hop 1.2.0-beta.1
  assert_success
  assert_output --partial "The record push was rejected: a merge landed on main while the hop ran."
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-rc.1
record 1.2.0-rc.1
push-record"
}
