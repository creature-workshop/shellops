#!/usr/bin/env bats
# Covers the release notes for a span of history: nothing between two refs is
# "No changes.", and commits naming reviews become the grouped, rendered notes.
# The git and forge reads are stubbed; the grouping and rendering are real, on
# the fixture releases.json.
#
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  untraced import "$SHELLOPS_DIR/lib/releases/notes.sh"
}

@test "releases__release_notes_between: no commit between the refs is No changes." {
  versions__list_commits() { @arr; }

  run releases__release_notes_between 0.65.0 origin/main t
  assert_success
  assert_output "No changes."
}

@test "releases__release_notes_between: the reviews the commits name, grouped and rendered under today's date" {
  versions__list_commits() {
    echo "versions__list_commits $1 $2" >&2
    printf '[{"hash":"a1","message":"fix: x (!7)","review_number":"7"}]\n'
  }
  releases__fetch_review_metadata() {
    echo "releases__fetch_review_metadata $2" >&2
    printf '[{"review_number":"7","title":"Fix the thing","author":"blizz","labels":["type/fix"]}]\n'
  }

  run --separate-stderr releases__release_notes_between 0.65.0 origin/main t
  assert_success
  assert_output --partial "Released on"
  assert_output --partial "Fix the thing (#7) @blizz"
  assert_stderr --partial "versions__list_commits 0.65.0 origin/main"
  assert_stderr --partial "releases__fetch_review_metadata t"
}

@test "releases__release_notes_date: names the month, the day with its suffix and the year" {
  run releases__release_notes_date
  assert_success
  assert_output --regexp '^[A-Z][a-z]+ [0-9]+(st|nd|rd|th), [0-9]{4} '
}
