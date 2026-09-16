#!/usr/bin/env bats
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
  forge_default_branch() { printf 'main\n'; }

  export FORGE_PR_TOKEN="t"
  unset FORGE_ADMIN_TOKEN

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"

  # The options the merge request was opened with, kept whole rather than in
  # the call log, which is one line per call.
  OPENED="$BATS_TEST_TMPDIR/opened.json"

  stub_trees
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

# Stand in for every git call the CLI makes, recording each and answering as a
# repository whose origin/main manifest records version $1.
stub_main_version() {
  MAIN_VERSION="$1"
  git() {
    echo "git $*" >> "$CALLS"
    case "$1" in
      show) printf '{"latest":"%s","stable":"0.65.0"}\n' "$MAIN_VERSION" ;;
      rev-parse) tree_at "${2%'^{tree}'}" ;;
      commit-tree) printf 'cafe1234\n' ;;
    esac
  }
}

# What each ref resolves to, given as "<ref>=<sha>" pairs; a ref named in none
# of them resolves to deadbeef, so by default the line stands at every tag.
stub_trees() {
  TREES="$*"
  tree_at() {
    local pair
    for pair in $TREES; do
      case "$pair" in
        "${1}="*)
          printf '%s\n' "${pair#*=}"
          return
          ;;
      esac
    done
    printf 'deadbeef\n'
  }
}

# No open merge request comes from the branch, which is how the forge layer
# answers: a failure, with the reason on stderr.
stub_no_open_promotion() {
  forge_review_for_branch() {
    echo "no open merge request" >&2
    return 1
  }
}

# One open merge request comes from the branch, at the given iid.
stub_open_promotion() {
  OPEN_IID="$1"
  forge_review_for_branch() { printf '{"iid":"%s","base":"main"}\n' "$OPEN_IID"; }
  forge_get_review() {
    echo "get_review $(@get "$1" '.review_number')" >> "$CALLS"
    printf '{"iid":"%s","html_url":"https://forge/mr/%s"}\n' "$OPEN_IID" "$OPEN_IID"
  }
}

# Record what the CLI writes to the forge, and answer as the forge does.
stub_forge_writes() {
  forge_create_review() {
    echo "create_review" >> "$CALLS"
    printf '%s\n' "$1" > "$OPENED"
    printf '{"iid":"214","webUrl":"https://forge/mr/214"}\n'
  }
  forge_request_review() {
    echo "request_review $(@get "$1" '.review_number') $(@get "$1" '.reviewer')" >> "$CALLS"
    printf '{}\n'
  }
}

# The forge names $1 as the user the token is.
stub_runner() {
  RUNNER="$1"
  forge_current_user() {
    echo "current_user" >> "$CALLS"
    printf '%s\n' "$RUNNER"
  }
}

# Answer as a repository whose auto-promote-until leaves the rungs named in $@
# to the release pipeline, and every other rung to a person; called with no
# rung, every hop is a person's. The reader itself is lib/bump/auto_promote.sh's,
# which arrives with the auto-promote-until key.
stub_auto_promote() {
  AUTOMATIC_RUNGS=" $* "
  rung_is_automatic() {
    case "$AUTOMATIC_RUNGS" in
      *" $1 "*) printf 'true\n' ;;
      *) printf 'false\n' ;;
    esac
  }
}

# The release notes come back canned, and every tag records its version.
stub_release_notes() {
  release_notes_between() {
    echo "release_notes_between $1 $2" >> "$CALLS"
    printf 'Released today.\n'
  }
  tag_for_version() { printf '%s\n' "$1"; }
}

# Fails the test if the branch is ever pushed.
forbid_push() {
  git() {
    echo "git $*" >> "$CALLS"
    case "$1" in
      push) echo "the branch should not have been pushed" >&2; return 1 ;;
      show) printf '{"latest":"%s","stable":"0.65.0"}\n' "$MAIN_VERSION" ;;
      rev-parse) tree_at "${2%'^{tree}'}" ;;
    esac
  }
}

@test "mode_field: reads the label, verb and check the mode asks for" {
  assert_equal "$(mode_field label)" "meta/promote"
  assert_equal "$(mode_field verb)" "promote"
  assert_equal "$(mode_field check)" "check_climb_up"

  ARG_MODE="release"
  assert_equal "$(mode_field label)" "meta/release"
  assert_equal "$(mode_field verb)" "release"
  assert_equal "$(mode_field check)" "check_climb_to_stable"
}

@test "channel_of: names the rung a prerelease sits on, and nothing for a clean version" {
  assert_equal "$(channel_of 0.66.0-dev.44)" "dev"
  assert_equal "$(channel_of 0.66.0-rc.2)" "rc"
  assert_equal "$(channel_of 0.65.0)" ""
}

@test "promotion_branch: names the branch for the version being promoted" {
  run promotion_branch "0.66.0-alpha.1"
  assert_success
  assert_output "promote/0.66.0-alpha.1"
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

@test "check_line_stands_at_rc: a line holding the rc tag's tree passes" {
  stub_trees "origin/main=beefcafe" "0.66.0-rc.1=beefcafe"

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_success
}

@test "check_line_stands_at_rc: a line that moved past the rc is refused, naming the tag and the tip" {
  stub_trees "origin/main=beefcafe"

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_failure 1
  assert_output --partial "origin/main stands at beefcafe"
  assert_output --partial "not at the 0.66.0-rc.1 tag"
  assert_output --partial "Promote to rc again"
}

@test "check_line_stands_at_rc: an rc no tag records is refused" {
  tag_for_version() { printf ''; }

  run check_line_stands_at_rc "0.66.0-rc.1"
  assert_failure 1
  assert_output --partial "no tag records the rc, 0.66.0-rc.1"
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

@test "manifest_on_line: fetches first, then reads the manifest at the remote's default branch" {
  run --separate-stderr manifest_on_line
  assert_success
  assert_equal "$(@get "$output" '.latest')" "0.66.0-dev.44"

  run cat "$CALLS"
  assert_line --index 0 "git fetch --quiet origin"
  assert_line --index 1 "git show origin/main:manifest.json"
}

@test "version_on_line and stable_on_line: read the manifest the line was read at" {
  __promote__MANIFEST='{"latest":"0.66.0-rc.1","stable":"0.65.0"}'
  assert_equal "$(version_on_line)" "0.66.0-rc.1"
  assert_equal "$(stable_on_line)" "0.65.0"
}

@test "assignees: --assignee names one, and the flag left off names whoever runs this" {
  assert_equal "$(@get "$(assignees)" '.[0]')" "runner"

  ARG_ASSIGNEE="blizz"
  assert_equal "$(@get "$(assignees)" '.[0]')" "blizz"
}

@test "assignees: a forge that cannot say who the token is names nobody, with a warning" {
  forge_current_user() { echo "no such verb" >&2; return 1; }

  run --separate-stderr assignees
  assert_success
  assert_equal "$(@len "$output")" "0"
  assert_stderr --partial "assigned to nobody"
}

@test "release_body: carries the release notes since the last stable" {
  __promote__MANIFEST='{"latest":"0.66.0-rc.2","stable":"0.65.0"}'
  ARG_MODE="release"

  run --separate-stderr release_body "0.66.0-rc.2" "0.66.0"
  assert_success
  assert_output --partial "## What ships since 0.65.0"
  assert_output --partial "Released today."
  assert_output --partial "launch readiness review"

  run cat "$CALLS"
  assert_line "release_notes_between 0.65.0 origin/main"
}

@test "release_body: no tag recording the last stable is a refusal" {
  __promote__MANIFEST='{"latest":"0.66.0-rc.2","stable":"0.65.0"}'
  ARG_MODE="release"
  tag_for_version() { printf ''; }

  run release_body "0.66.0-rc.2" "0.66.0"
  assert_failure 1
  assert_output --partial "no tag records the last stable"
}

@test "climb_body: says the climb and carries no notes" {
  run climb_body "0.66.0-dev.44" "0.66.0-alpha.1"
  assert_success
  assert_output --partial "from \`0.66.0-dev.44\` to \`0.66.0-alpha.1\`"
  refute_output --partial "What ships"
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
  assert_equal "$(printf '%s' "$stderr" | grep -c 'Plan: 0.66.0-dev.44 -> 0.66.0-alpha.1, carrying meta/promote.')" "1"

  run cat "$CALLS"
  assert_output --partial "git commit-tree deadbeef -p deadbeef -m promote: 0.66.0-alpha.1"
  assert_output --partial "git push --quiet origin cafe1234:refs/heads/promote/0.66.0-alpha.1"
}

@test "main: opens the merge request with the promotion's title, branch and label" {
  ARG_ASSIGNEE="blizz"

  run --separate-stderr main
  assert_success

  local options
  options="$(cat "$OPENED")"
  assert_equal "$(@get "$options" '.title')" "promote: 0.66.0-alpha.1"
  assert_equal "$(@get "$options" '.head')" "promote/0.66.0-alpha.1"
  assert_equal "$(@get "$options" '.base')" "main"
  assert_equal "$(@get "$options" '.labels[0]')" "meta/promote"
  assert_equal "$(@get "$options" '.assignees[0]')" "blizz"
  assert_equal "$(@get "$options" '.token')" "t"
}

@test "plan_promotion: the climb as latest and planned, checked" {
  __promote__MANIFEST='{"latest":"0.66.0-dev.44","stable":"0.65.0"}'

  run --separate-stderr plan_promotion
  assert_success
  assert_equal "$(@get "$output" '.latest')" "0.66.0-dev.44"
  assert_equal "$(@get "$output" '.planned')" "0.66.0-alpha.1"
  assert_stderr --partial "Plan: 0.66.0-dev.44 -> 0.66.0-alpha.1"
}

@test "main: the release line is the forge's default branch, whatever it is called" {
  forge_default_branch() { printf 'trunk\n'; }

  run --separate-stderr main
  assert_success

  local options
  options="$(cat "$OPENED")"
  assert_equal "$(@get "$options" '.base')" "trunk"

  run cat "$CALLS"
  assert_line "git show origin/trunk:manifest.json"
  assert_line --partial "git push --quiet origin cafe1234:refs/heads/promote/0.66.0-alpha.1"
}

@test "main: --release carries the release label, plans the clean version, and writes what ships" {
  stub_main_version "0.66.0-rc.2"

  run --separate-stderr main --release
  assert_success

  local options
  options="$(cat "$OPENED")"
  assert_equal "$(@get "$options" '.title')" "release: 0.66.0"
  assert_equal "$(@get "$options" '.labels[0]')" "meta/release"
  assert_equal "$(@get "$options" '.assignees[0]')" "runner"

  run @get "$options" '.body'
  assert_output --partial "## What ships since 0.65.0"
  assert_output --partial "Released today."
}

@test "main: an open promotion is printed as it stands, and nothing is opened" {
  stub_open_promotion 207

  run --separate-stderr main
  assert_success
  assert_output "https://forge/mr/207"

  run cat "$CALLS"
  refute_output --partial "create_review"
  refute_output --partial "git push"
}

@test "main: a plan that is not a climb is refused before anything is pushed" {
  stub_main_version "0.65.0"
  forbid_push

  run main
  assert_failure 1
  assert_output --partial "plans a dev series rather than a rung"

  run cat "$CALLS"
  refute_output --partial "git push"
  refute_output --partial "create_review"
}

@test "main: a hop the release pipeline owns is refused before anything is pushed" {
  stub_auto_promote dev alpha beta rc
  forbid_push

  run main
  assert_failure 1
  assert_output --partial "the release pipeline mints alpha on its own"

  run cat "$CALLS"
  refute_output --partial "git push"
  refute_output --partial "create_review"
}

@test "main: --release from a line that moved past the rc is refused before anything is pushed" {
  stub_main_version "0.66.0-rc.2"
  stub_trees "origin/main=beefcafe"
  forbid_push

  run main --release
  assert_failure 1
  assert_output --partial "not at the 0.66.0-rc.2 tag"

  run cat "$CALLS"
  refute_output --partial "git push"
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
