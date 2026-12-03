#!/usr/bin/env bats
# shellcheck disable=SC2034  # ARG_* globals here configure the sourced CLI under test
# Covers the publish CLI's release body end to end on GitLab: the span since
# the baseline tag is read whole, the merge-commit footer GitLab writes is the
# one line naming the review, and that review comes back off the forge as a
# grouped bullet. The git read and the forge's review read are stubbed; the
# forge's own reader of commit text, the grouping and the rendering are real,
# on the fixture releases.yaml.
#
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317,SC2030,SC2031

setup() {
  load helpers/setup.bash

  export SHELLOPS_FORGE=gitlab
  export FORGE_ADMIN_TOKEN="t"

  source "$SHELLOPS_DIR/cli/publish-release"
  load helpers/releases.bash

  CALLS="$BATS_TEST_TMPDIR/calls"
  : > "$CALLS"

  versions__get_relevant_baseline_tag() { printf '0.66.0-dev.90\n'; }

  # The lines a span changed are git's to read and the areas are the
  # repository's to declare. This suite covers neither, so the span changed
  # no lines and the repository declares no areas.
  git__changed_lines() { @copy "$1" ''; }
  areas__load_areas_config() { :; }
}

teardown() {
  unset SHELLOPS_FORGE FORGE_ADMIN_TOKEN
}

# The commit text of a span as GitLab's semi-linear history writes it: the
# release record, the merge commit whose footer names the review, and the
# reviewed commit itself, which names nothing.
stub_gitlab_span() {
  git__commit_text() {
    echo "git__commit_text $1" >> "$CALLS"
    printf '%s\n' \
      'chore: release 0.66.0-dev.91 (!537)' \
      'Release-Record: 0.66.0-dev.91' \
      "Merge branch 'fix/ops-903-release-notes' into 'main'" \
      'fix: the release notes name the reviews they carry' \
      'See merge request org/tool!537' \
      'fix: the release notes name the reviews they carry'
  }
}

# The forge answers for the one review the span names, and refuses any other.
stub_forge_reviews() {
  forge__get_review() {
    @get __stub_forge_reviews__review_number "$1" '.review_number'
    @get __stub_forge_reviews__token "$1" '.token'
    echo "forge__get_review $__stub_forge_reviews__review_number $__stub_forge_reviews__token" >> "$CALLS"
    @get __stub_forge_reviews__first "$1" '.review_number'
    case "$__stub_forge_reviews__first" in
      537) printf '{"title":"The release notes name the reviews they carry","user":{"login":"blizz"},"labels":[{"name":"fix"},{"name":"release-chain"}]}\n' ;;
      *) echo "unexpected review: $1" >&2; return 1 ;;
    esac
  }
}

@test "build_body: on GitLab, the review the merge-commit footer names is the release's bullet" {
  stub_gitlab_span
  stub_forge_reviews

  run build_body 0.66.0-dev.91
  assert_success
  assert_output --partial "Released on"
  assert_output --partial "## Features"
  # shellcheck disable=SC2016  # the bullet quotes its inline label with backticks
  assert_output --partial '`release-chain` The release notes name the reviews they carry (!537) @blizz'

  run cat "$CALLS"
  assert_line "git__commit_text 0.66.0-dev.90..0.66.0-dev.91"
  assert_line "forge__get_review 537 t"
}

@test "build_title: a minor or major release carries its line's name after the version, and the version alone when the manifest names none" {
  versions__get_release_type() { printf 'minor\n'; }
  manifest__get() { printf 'Small Update\n'; }
  run build_title 1.3.0
  assert_output "1.3.0: Small Update"

  manifest__get() { printf '\n'; }
  run build_title 1.3.0
  assert_output "1.3.0"
}

@test "build_body: a span naming no review is the date line alone" {
  git__commit_text() { printf 'chore: release 0.66.0-dev.91\nRelease-Record: 0.66.0-dev.91\n'; }
  forge__get_review() { echo "the forge should not have been asked" >&2; return 1; }

  run build_body 0.66.0-dev.91
  assert_success
  assert_line --index 0 --regexp '^Released on '
  refute_output --partial "##"
}

@test "build_body: no commit since the baseline is No changes." {
  git__commit_text() { :; }

  run build_body 0.66.0-dev.91
  assert_success
  assert_output "No changes."
}
