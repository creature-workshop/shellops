#!/usr/bin/env bats
# Covers lib/releases/hop.sh: the climb a dev tag's own pipeline makes with no
# merge request. The rungs up to auto-promote-until, each proven and minted on
# the one record rewritten in place; the stop at the key, naming the rung, the
# commit and the command that opens the reviewed hop; the tag above dev that
# climbs nothing; the red candidate; the release line that moved off the
# record; the rung another run already minted; the version no tag records;
# and the lease a merge broke. The manifest, the tags, the candidate proof and
# the rewrite-and-push seams are recorded rather than run.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/releases/hop.sh"

  # The climb runs as the tag pipeline does: the release line named, the
  # checkout standing at the tag.
  export CI_DEFAULT_BRANCH="main"

  # What the repository declares, and what its tags record: "<version>:<commit>"
  # pairs, which versions__tag_for_version and git__commit_of read back. The line's tip
  # follows each rewrite the origin accepts, and a rewrite's commit is named
  # for its version.
  KEY="rc"
  CHANNEL="dev"
  TAGS="1.2.0-dev.7:aaa111"
  LINE_TIP="aaa111"
  CANDIDATE="green"
  REWRITE_PUSH="accepted"
  HEAD_COMMIT="aaa111"

  manifest__present() { @true; }
  manifest__get() {
    case "$1" in
      bump__default_channel) printf '%s\n' "$CHANNEL" ;;
    esac
  }

  # The key's readers, as lib/bump/auto_promote.sh answers them: the key as
  # declared, and a rung the pipeline owns when it ranks at or below the key.
  bump__auto_promote_until() { printf '%s\n' "$KEY"; }
  bump__rung_is_automatic() {
    local rung key
    rung="$(rung_rank "$1")"
    key="$(rung_rank "$KEY")"
    if [ -n "$rung" ] && [ -n "$key" ] && [ "$rung" -le "$key" ]; then
      @true
    else
      @false
    fi
  }

  versions__tag_for_version() { tag_recording "$1"; }
  git__commit_of() {
    case "$1" in
      FETCH_HEAD) line_tip ;;
      HEAD) head_commit ;;
      *) commit_of_tag "$1" ;;
    esac
  }
  git() {
    case "$1" in
      fetch) return 0 ;;
      *) command git "$@" ;;
    esac
  }

  # The seams run inside the climb's command substitutions, so what they
  # change is kept in files rather than variables.
  STATE="$BATS_TEST_TMPDIR/state"
  mkdir -p "$STATE"
  STEPS="$BATS_TEST_TMPDIR/steps"
  : > "$STEPS"
  releases__release_candidate() {
    printf 'candidate %s %s\n' "$1" "$2" >> "$STEPS"
    [ "$CANDIDATE" = green ]
  }
  releases__prepare__rewrite() {
    printf 'rewrite %s\n' "$1" >> "$STEPS"
    printf 'rewritten-%s\n' "$1" > "$STATE/head"
    printf '%s:rewritten-%s\n' "$1" "$1" >> "$STATE/tags"
  }
  releases__prepare__push_rewrite() {
    printf 'push-rewrite over %s\n' "$1" >> "$STEPS"
    if [ "$REWRITE_PUSH" = accepted ]; then
      head_commit > "$STATE/line_tip"
      return 0
    fi
    return 1
  }
  releases__push_release_tag() { printf 'push-tag %s\n' "$1" >> "$STEPS"; }
}

# The commit the release line stands at: what the last accepted rewrite
# left, else where the case put it.
line_tip() {
  cat "$STATE/line_tip" 2>/dev/null || printf '%s\n' "$LINE_TIP"
}

# The commit the checkout stands at: the last rewrite, else the tag's.
head_commit() {
  cat "$STATE/head" 2>/dev/null || printf '%s\n' "$HEAD_COMMIT"
}

# Every tag the repository holds, as "<version>:<commit>": the case's, then
# each one a rewrite minted.
tags() {
  printf '%s\n' "$TAGS"
  cat "$STATE/tags" 2>/dev/null || true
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
  for __entry in $(tags); do
    case "$__entry" in
      "$1:"*) printf '%s\n' "$1" ; return 0 ;;
    esac
  done
}

# The commit the tag <tag> stands on; non-zero when no tag records it.
commit_of_tag() {
  for __entry in $(tags); do
    case "$__entry" in
      "$1:"*) printf '%s\n' "${__entry#*:}" ; return 0 ;;
    esac
  done

  return 1
}

@test "releases__release_hop: climbs every rung to the key on the one record, each proven from the rewrite before it" {
  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "Minted 1.2.0-alpha.1"
  assert_output --partial "Minted 1.2.0-beta.1"
  assert_output --partial "Minted 1.2.0-rc.1"
  assert_output --partial "The stable rung is a person's"
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-alpha.1
rewrite 1.2.0-alpha.1
push-rewrite over aaa111
push-tag 1.2.0-alpha.1
candidate rewritten-1.2.0-alpha.1 1.2.0-beta.1
rewrite 1.2.0-beta.1
push-rewrite over rewritten-1.2.0-alpha.1
push-tag 1.2.0-beta.1
candidate rewritten-1.2.0-beta.1 1.2.0-rc.1
rewrite 1.2.0-rc.1
push-rewrite over rewritten-1.2.0-beta.1
push-tag 1.2.0-rc.1"
}

@test "releases__release_hop: the rung above the key is a person's, and the log says how to open it" {
  KEY="dev"

  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "The alpha rung is a person's"
  assert_output --partial "auto-promote-until names dev"
  assert_output --partial "aaa111 is the commit it would carry"
  assert_output --partial "ops promote --up"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: the hop past rc points at the --release merge request" {
  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "rewritten-1.2.0-rc.1 is the commit it would carry"
  assert_output --partial "ops promote --release"
}

@test "releases__release_hop: a tag above dev climbs nothing" {
  TAGS="1.2.0-beta.1:aaa111"

  run releases__release_hop 1.2.0-beta.1
  assert_success
  assert_output --partial "1.2.0-beta.1 stands on the beta rung; a climb is the dev tag's own"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: a clean version stands on the ladder's top rung, and climbs nothing" {
  TAGS="1.2.0:aaa111"

  run releases__release_hop 1.2.0
  assert_success
  assert_output --partial "1.2.0 stands on the stable rung"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: a red candidate mints nothing, and the climb fails there" {
  CANDIDATE="red"

  run releases__release_hop 1.2.0-dev.7
  assert_failure
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-alpha.1"
}

@test "releases__release_hop: a release line that moved off the record is left alone" {
  LINE_TIP="bbb222"

  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "main stands at bbb222, no longer at the aaa111 this climb was on"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: a rung another run minted is nothing to add to" {
  TAGS="1.2.0-dev.7:aaa111 1.2.0-alpha.1:ccc333"

  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "1.2.0-alpha.1 is already tagged"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: a version no tag records has no commit to climb from" {
  TAGS=""

  run releases__release_hop 1.2.0-dev.7
  assert_failure
  assert_output --partial "no tag records 1.2.0-dev.7"
  assert_equal "$(cat "$STEPS")" ""
}

@test "releases__release_hop: a lease a merge broke ends the climb at the rung it had, with no tag behind" {
  releases__prepare__push_rewrite() {
    printf 'push-rewrite over %s\n' "$1" >> "$STEPS"
    case "$(head_commit)" in
      rewritten-1.2.0-beta.1) return 1 ;;
    esac
    head_commit > "$STATE/line_tip"
  }

  run releases__release_hop 1.2.0-dev.7
  assert_success
  assert_output --partial "Minted 1.2.0-alpha.1"
  assert_output --partial "The record push was refused: a merge landed on main while the climb ran. 1.2.0-beta.1 is not minted here"
  refute_output --partial "Minted 1.2.0-beta.1"
  assert_equal "$(cat "$STEPS")" "candidate aaa111 1.2.0-alpha.1
rewrite 1.2.0-alpha.1
push-rewrite over aaa111
push-tag 1.2.0-alpha.1
candidate rewritten-1.2.0-alpha.1 1.2.0-beta.1
rewrite 1.2.0-beta.1
push-rewrite over rewritten-1.2.0-alpha.1"
}
