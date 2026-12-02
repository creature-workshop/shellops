#!/usr/bin/env bats
# shellcheck disable=SC2034  # ARG_* globals here configure the sourced CLI under test
# Covers the promote CLI's own decisions: the version it plans off main, the
# climbs it refuses, the hops it leaves to the release pipeline, the release it
# refuses off the rc tag, the branch and line it writes, and what it does when
# the promotion it would open is already open. The git and forge edges are
# stubbed, so no repository is read and nothing reaches the network.
#
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  source "$SHELLOPS_DIR/cli/promote"

  ARG_MODE="up"
  ARG_ASSIGNEE=""
  ARG_REVIEWER=""
  __promote__LINE="main"
  forge__default_branch() { printf 'main\n'; }

  export FORGE_PR_TOKEN="t"
  unset FORGE_ADMIN_TOKEN

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"

  # The options the merge request was opened with, kept whole rather than in
  # the call log, which is one line per call.
  OPENED="$BATS_TEST_TMPDIR/opened.json"

  stub_line_matches_rc true
  stub_earned_rc
  stub_main_version "0.66.0-dev.44"
  stub_no_open_promotion
  stub_forge_writes
  stub_runner "runner"
  stub_release_notes
  stub_auto_promote
}

teardown() {
  unset FORGE_PR_TOKEN
}

# Stand in for every git primitive the CLI reaches, recording each and
# answering as a repository whose origin/main lock records version $1.
stub_main_version() {
  MAIN_VERSION="$1"
  git__fetch_prune() { echo "fetch $1" >> "$CALLS"; }
  git__file_at() {
    echo "file_at $1 $2" >> "$CALLS"
    printf '{"seeds":{"doc":1,"line":2},"release":{"latest":"%s","stable":"0.65.0"},"dependencies":{},"features":{}}\n' "$MAIN_VERSION"
  }
  git__commit_of() { printf 'deadbeef\n'; }
  git__publish_empty_commit() {
    echo "publish $1 $2 $3 $4" >> "$CALLS"
    printf 'cafe1234\n'
  }
}

# Answer whether the line and an rc tag hold the same files outside the
# version files: $1 is true or false, as git__trees_match_outside prints it.
# The version files are the lock alone, so no ecosystem is read.
stub_line_matches_rc() {
  LINE_MATCHES_RC="$1"
  releases__release_files() { printf '[".ops/lock"]\n'; }
  git__trees_match_outside() {
    echo "trees_match_outside $1 $2" >> "$CALLS"
    printf '%s\n' "$LINE_MATCHES_RC"
  }
}

# Answer as a remote whose tags record $1 as the rc of the line's tip. Called
# with no argument, the tip has no rc.
stub_earned_rc() {
  EARNED_RC="${1:-}"
  git__remotes__fetch_tags() { echo "fetch_tags $1" >> "$CALLS"; }
  releases__attempt__earned() {
    echo "earned $1 $2" >> "$CALLS"
    printf '%s\n' "$EARNED_RC"
  }
}

# No open merge request comes from the branch, which is how the forge layer
# answers: a failure, with the reason on stderr.
stub_no_open_promotion() {
  forge__review_for_branch() {
    echo "no open merge request" >&2
    return 1
  }
}

# One open merge request comes from the branch, at the given iid.
stub_open_promotion() {
  OPEN_IID="$1"
  forge__review_for_branch() { printf '{"iid":"%s","base":"main"}\n' "$OPEN_IID"; }
  forge__get_review() {
    @get __stub_open_promotion__review_number "$1" '.review_number'
    echo "get_review $__stub_open_promotion__review_number" >> "$CALLS"
    printf '{"iid":"%s","html_url":"https://forge/mr/%s"}\n' "$OPEN_IID" "$OPEN_IID"
  }
}

# Record what the CLI writes to the forge, and answer as the forge does.
stub_forge_writes() {
  forge__create_review() {
    echo "create_review" >> "$CALLS"
    printf '%s\n' "$1" > "$OPENED"
    printf '{"iid":"214","webUrl":"https://forge/mr/214"}\n'
  }
  forge__request_review() {
    @get __stub_forge_writes__review_number "$1" '.review_number'
    @get __stub_forge_writes__reviewer "$1" '.reviewer'
    echo "request_review $__stub_forge_writes__review_number $__stub_forge_writes__reviewer" >> "$CALLS"
    printf '{}\n'
  }
}

# The forge names $1 as the user the token is.
stub_runner() {
  RUNNER="$1"
  forge__current_user() {
    echo "current_user" >> "$CALLS"
    printf '%s\n' "$RUNNER"
  }
}

# Answer as a repository whose auto-promote-until leaves the rungs named in $@
# to the release pipeline, and every other rung to a person; called with no
# rung, every hop is a person's. Stands in for lib/bump/auto_promote.sh's
# reader, so no manifest is needed.
stub_auto_promote() {
  AUTOMATIC_RUNGS=" $* "
  bump__rung_is_automatic() {
    case "$AUTOMATIC_RUNGS" in
      *" $1 "*) printf 'true\n' ;;
      *) printf 'false\n' ;;
    esac
  }
}

# The release notes come back canned, and every tag records its version.
stub_release_notes() {
  releases__release_notes_between() {
    echo "releases__release_notes_between $1 $2" >> "$CALLS"
    printf 'Released today.\n'
  }
  versions__tag_for_version() { printf '%s\n' "$1"; }
}

# Fails the test if the branch is ever published.
forbid_push() {
  git__publish_empty_commit() {
    echo "publish $*" >> "$CALLS"
    echo "the branch should not have been published" >&2
    return 1
  }
}

@test "mode_field: reads the label, verb and check the mode asks for" {
  assert_equal "$(mode_field label)" "release/promote"
  assert_equal "$(mode_field verb)" "promote"
  assert_equal "$(mode_field check)" "check_climb_up"

  ARG_MODE="release"
  assert_equal "$(mode_field label)" "release/stable"
  assert_equal "$(mode_field verb)" "release"
  assert_equal "$(mode_field check)" "check_climb_to_stable"
}

@test "promotion_line: the commit message and title open with the mode's verb" {
  run promotion_line "0.66.0-alpha.1"
  assert_success
  assert_output "promote: 0.66.0-alpha.1"

  ARG_MODE="release"
  run promotion_line "0.66.0"
  assert_success
  assert_output "release: 0.66.0"
}

@test "planned_version: --up moves the version one rung up the ladder" {
  run planned_version "0.66.0-dev.44"
  assert_success
  assert_output "0.66.0-alpha.1"
}

@test "planned_version: --release plans the clean version at the same base" {
  ARG_MODE="release"

  run planned_version "0.66.0-rc.2"
  assert_success
  assert_output "0.66.0"
}

@test "check_climb_up: a prerelease has a rung above it" {
  run check_climb_up "0.66.0-beta.3"
  assert_success
}

@test "check_climb_up: a clean version is refused, because it plans a dev series" {
  run check_climb_up "0.65.0"
  assert_failure 1
  assert_output --partial "plans a dev series rather than a rung"
}

@test "check_rung_is_rc: the rc is what stable is earned from" {
  run check_rung_is_rc "0.66.0-rc.1"
  assert_success
}

@test "check_rung_is_rc: a rung below rc is refused" {
  run check_rung_is_rc "0.66.0-alpha.1"
  assert_failure 1
  assert_output --partial "stable is earned from the rc alone"
}

@test "check_climb_to_stable: an rc the line still stands at is what a release climbs from" {
  run check_climb_to_stable "0.66.0-rc.1"
  assert_success
}

@test "check_line_stands_at_rc: a line that matches the rc tag outside the version files passes" {
  stub_line_matches_rc true

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_success

  run cat "$CALLS"
  assert_line "trees_match_outside origin/main 0.66.0-rc.1"
}

@test "check_line_stands_at_rc: a line that differs from the rc tag in another file is refused, naming the tag and the tip" {
  stub_line_matches_rc false

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_failure 1
  assert_output --partial "origin/main stands at deadbeef"
  assert_output --partial "differs from the 0.66.0-rc.1 tag outside the version files"
  assert_output --partial "Promote to rc again"
}

@test "check_line_stands_at_rc: an rc no tag records is refused" {
  versions__tag_for_version() { printf ''; }

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_failure 1
  assert_output --partial "no tag records the rc, 0.66.0-rc.1"
}

@test "rc_on_line: prints the rc the line records, and reads no tags" {
  __promote__RECORD='{"latest":"0.66.0-rc.2","stable":"0.65.0"}'

  run rc_on_line
  assert_success
  assert_output "0.66.0-rc.2"

  run cat "$CALLS"
  refute_output --partial "fetch_tags"
}

@test "rc_on_line: a line that records a dev version prints the rc an attempt recorded for its tip" {
  __promote__RECORD='{"latest":"0.66.0-dev.212","stable":"0.65.0"}'
  stub_earned_rc "0.66.0-rc.7"

  run rc_on_line
  assert_success
  assert_output "0.66.0-rc.7"

  run cat "$CALLS"
  assert_line --index 0 "fetch_tags origin"
  assert_line --index 1 "earned deadbeef rc"
}

@test "rc_on_line: a tip with no rc is refused, naming the tip and the version it records" {
  __promote__RECORD='{"latest":"0.66.0-dev.212","stable":"0.65.0"}'
  stub_earned_rc

  run rc_on_line
  assert_failure 1
  assert_output --partial "origin/main stands at deadbeef"
  assert_output --partial "records 0.66.0-dev.212 and has no rc of its own"
  assert_output --partial "Wait for its certification attempt"
}

@test "rc_earned_by: tags that cannot be fetched are a refusal that names the remote" {
  git__remotes__fetch_tags() { return 1; }

  run rc_earned_by deadbeef
  assert_failure 1
  assert_output --partial "the tags of origin could not be fetched"

  run cat "$CALLS"
  refute_output --partial "earned"
}

@test "check_hop_needs_review: a rung above auto-promote-until is a person's to open" {
  stub_auto_promote dev alpha beta rc

  run check_hop_needs_review "0.66.0"
  assert_success
}

@test "check_hop_needs_review: a rung the release pipeline mints is refused" {
  stub_auto_promote dev alpha beta rc

  run check_hop_needs_review "0.66.0-rc.1"
  assert_failure 1
  assert_output --partial "the release pipeline mints rc on its own"
  assert_output --partial "nothing to open"
}

@test "check_promotion: runs the check the mode names" {
  ARG_MODE="release"

  run check_promotion "0.66.0-beta.1" "0.66.0"
  assert_failure 1
  assert_output --partial "stable is earned from the rc alone"
}

@test "check_promotion: the hop the pipeline owns is refused before the mode's own check" {
  stub_auto_promote dev alpha beta rc

  run check_promotion "0.65.0" "0.66.0-dev.1"
  assert_failure 1
  assert_output --partial "the release pipeline mints dev on its own"
  refute_output --partial "plans a dev series rather than a rung"
}

@test "record_on_line: fetches first, then reads the lock at the remote's default branch" {
  run --separate-stderr record_on_line
  assert_success
  @get latest "$output" '.latest'
  assert_equal "$latest" "0.66.0-dev.44"

  run cat "$CALLS"
  assert_line --index 0 "fetch origin"
  assert_line --index 1 "file_at origin/main .ops/lock"
}

@test "record_on_line: a line whose lock records no version is read from the manifest.json it still carries" {
  git__file_at() {
    echo "file_at $1 $2" >> "$CALLS"
    case "$2" in
      .ops/lock) printf '{"seeds":{"doc":1,"line":2},"dependencies":{},"features":{}}\n' ;;
      manifest.json) printf '{"latest":"0.65.0-dev.3","stable":"0.64.0"}\n' ;;
    esac
  }

  run --separate-stderr record_on_line
  assert_success
  @get latest "$output" '.latest'
  assert_equal "$latest" "0.65.0-dev.3"

  run cat "$CALLS"
  assert_line --index 1 "file_at origin/main .ops/lock"
  assert_line --index 2 "file_at origin/main manifest.json"
}

@test "version_on_line and stable_on_line: read the record the line was read at" {
  __promote__RECORD='{"latest":"0.66.0-rc.1","stable":"0.65.0"}'
  assert_equal "$(version_on_line)" "0.66.0-rc.1"
  assert_equal "$(stable_on_line)" "0.65.0"
}

@test "assignees: --assignee names one, and the flag left off names whoever runs this" {
  @get first "$(assignees)" '.[0]'
  assert_equal "$first" "runner"

  ARG_ASSIGNEE="blizz"
  @get first_first "$(assignees)" '.[0]'
  assert_equal "$first_first" "blizz"
}

@test "assignees: a forge that cannot say who the token is names nobody, with a warning" {
  forge__current_user() { echo "no such verb" >&2; return 1; }

  run --separate-stderr assignees
  assert_success
  @len count "$output"
  assert_equal "$count" "0"
  assert_stderr --partial "assigned to nobody"
}

@test "release_body: prints the heading, then the release notes since the last stable version" {
  __promote__RECORD='{"latest":"0.66.0-rc.2","stable":"0.65.0"}'
  ARG_MODE="release"

  run --separate-stderr release_body "0.66.0-rc.2" "0.66.0"
  assert_success
  assert_line --index 0 "## What's shipped since 0.65.0"
  assert_output --partial "Released today."

  run cat "$CALLS"
  assert_line "releases__release_notes_between 0.65.0 origin/main"
}

@test "release_body: no tag recording the last stable is a refusal" {
  __promote__RECORD='{"latest":"0.66.0-rc.2","stable":"0.65.0"}'
  ARG_MODE="release"
  versions__tag_for_version() { printf ''; }

  run release_body "0.66.0-rc.2" "0.66.0"
  assert_failure 1
  assert_output --partial "no tag records the last stable"
}

@test "climb_body: prints one line with the two versions" {
  run climb_body "0.66.0-dev.44" "0.66.0-alpha.1"
  assert_success
  assert_output "Promotes this repository from 0.66.0-dev.44 to 0.66.0-alpha.1."
}

@test "template_text: fails when the template file is missing" {
  run template_text nothing
  assert_failure 1
  assert_output --partial "nothing.template.md is missing"
}

@test "request_review: asks nobody, and reaches the forge not at all, without --reviewer" {
  run request_review 214
  assert_success

  run cat "$CALLS"
  refute_output --partial "request_review"
}

@test "request_review: asks the reviewer --reviewer named" {
  ARG_REVIEWER="jerrod"

  run request_review 214
  assert_success

  run cat "$CALLS"
  assert_output --partial "request_review 214 jerrod"
}

@test "main: prints the plan, pushes the branch and prints the merge request" {
  run --separate-stderr main

  assert_success
  assert_output "https://forge/mr/214"
  assert_equal "$(printf '%s' "$stderr" | grep -c 'Plan: 0.66.0-dev.44 -> 0.66.0-alpha.1, carrying release/promote.')" "1"

  run cat "$CALLS"
  assert_output --partial "publish origin origin/main promote/0.66.0-alpha.1 promote: 0.66.0-alpha.1"
}

@test "main: opens the merge request with the promotion's title, branch and label" {
  ARG_ASSIGNEE="blizz"

  run --separate-stderr main
  assert_success

  local options
  options="$(cat "$OPENED")"
  @get title "$options" '.title'
  assert_equal "$title" "promote: 0.66.0-alpha.1"
  @get head "$options" '.head'
  assert_equal "$head" "promote/0.66.0-alpha.1"
  @get base "$options" '.base'
  assert_equal "$base" "main"
  @get labels "$options" '.labels[0]'
  assert_equal "$labels" "release/promote"
  @get assignees "$options" '.assignees[0]'
  assert_equal "$assignees" "blizz"
  @get token "$options" '.token'
  assert_equal "$token" "t"
}

@test "plan_promotion: the climb as latest and planned, checked" {
  __promote__RECORD='{"latest":"0.66.0-dev.44","stable":"0.65.0"}'

  run --separate-stderr plan_promotion
  assert_success
  @get latest "$output" '.latest'
  assert_equal "$latest" "0.66.0-dev.44"
  @get planned "$output" '.planned'
  assert_equal "$planned" "0.66.0-alpha.1"
  assert_stderr --partial "Plan: 0.66.0-dev.44 -> 0.66.0-alpha.1"
}

@test "plan_promotion: --release climbs from the rc recorded off the line to the clean version" {
  ARG_MODE="release"
  __promote__RECORD='{"latest":"0.66.0-dev.212","stable":"0.65.0"}'
  stub_earned_rc "0.66.0-rc.7"

  run --separate-stderr plan_promotion
  assert_success
  @get latest "$output" '.latest'
  assert_equal "$latest" "0.66.0-rc.7"
  @get planned "$output" '.planned'
  assert_equal "$planned" "0.66.0"
  assert_stderr --partial "Plan: 0.66.0-rc.7 -> 0.66.0"
}

@test "main: the release line is the forge's default branch, whatever it is called" {
  forge__default_branch() { printf 'trunk\n'; }

  run --separate-stderr main
  assert_success

  local options
  options="$(cat "$OPENED")"
  @get base "$options" '.base'
  assert_equal "$base" "trunk"

  run cat "$CALLS"
  assert_line "file_at origin/trunk .ops/lock"
  assert_line --partial "publish origin origin/trunk promote/0.66.0-alpha.1"
}

@test "main: --release carries the release label, plans the clean version, and writes what ships" {
  stub_main_version "0.66.0-rc.2"

  run --separate-stderr main --release
  assert_success

  local options
  options="$(cat "$OPENED")"
  @get title "$options" '.title'
  assert_equal "$title" "release: 0.66.0"
  @get labels "$options" '.labels[0]'
  assert_equal "$labels" "release/stable"
  @get assignees "$options" '.assignees[0]'
  assert_equal "$assignees" "runner"

  run printing @get "$options" '.body'
  assert_line --index 0 "## What's shipped since 0.65.0"
  assert_output --partial "Released today."
}

@test "main: an open promotion is printed as it stands, and nothing is opened" {
  stub_open_promotion 207

  run --separate-stderr main
  assert_success
  assert_output "https://forge/mr/207"

  run cat "$CALLS"
  refute_output --partial "create_review"
  refute_output --partial "publish"
}

@test "main: a plan that is not a climb is refused before anything is pushed" {
  stub_main_version "0.65.0"
  forbid_push

  run main
  assert_failure 1
  assert_output --partial "plans a dev series rather than a rung"

  run cat "$CALLS"
  refute_output --partial "publish"
  refute_output --partial "create_review"
}

@test "main: a hop the release pipeline owns is refused before anything is pushed" {
  stub_auto_promote dev alpha beta rc
  forbid_push

  run main
  assert_failure 1
  assert_output --partial "the release pipeline mints alpha on its own"

  run cat "$CALLS"
  refute_output --partial "publish"
  refute_output --partial "create_review"
}

@test "main: --release from a line that differs from the rc outside the version files is refused before anything is pushed" {
  stub_main_version "0.66.0-rc.2"
  stub_line_matches_rc false
  forbid_push

  run main --release
  assert_failure 1
  assert_output --partial "differs from the 0.66.0-rc.2 tag outside the version files"

  run cat "$CALLS"
  refute_output --partial "publish"
  refute_output --partial "create_review"
}

@test "main: --release from a line that records a dev version opens the release of the rc recorded for its tip" {
  stub_main_version "0.66.0-dev.212"
  stub_earned_rc "0.66.0-rc.7"

  run --separate-stderr main --release
  assert_success

  local options
  options="$(cat "$OPENED")"
  @get title "$options" '.title'
  assert_equal "$title" "release: 0.66.0"
  assert_stderr --partial "Plan: 0.66.0-rc.7 -> 0.66.0"
}

@test "main: --release from a tip with no rc is refused before anything is pushed" {
  stub_main_version "0.66.0-dev.212"
  stub_earned_rc
  forbid_push

  run main --release
  assert_failure 1
  assert_output --partial "has no rc of its own"

  run cat "$CALLS"
  refute_output --partial "publish"
  refute_output --partial "create_review"
}

@test "main: no forge token is a refusal before main is even read" {
  unset FORGE_PR_TOKEN

  run main
  assert_failure 1
  assert_output --partial "No forge token"

  run cat "$CALLS"
  assert_output ""
}

@test "parse_args: --assignee without a value is a usage error" {
  run parse_args --assignee
  assert_failure 1
  assert_output --partial "Missing value for --assignee"
}

@test "parse_args: an unknown option is a usage error" {
  run parse_args --sideways
  assert_failure 1
  assert_output --partial "Unknown option: --sideways"
}
