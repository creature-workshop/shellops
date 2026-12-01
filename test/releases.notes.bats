#!/usr/bin/env bats
# Covers the release notes for a span of history: nothing between two refs is
# "No changes.", the reviews the span names are read the way the forge writes
# them into history, each once, and become the grouped, rendered notes. The
# git and forge reads are stubbed; the grouping and rendering are real, on the
# fixture releases.json.
#
# Those overrides look unreachable to the linter, hence the next directive.
# shellcheck disable=SC2317

setup() {
  load helpers/setup.bash

  untraced import "$SHELLOPS_DIR/lib/releases/notes.sh"
  load helpers/releases.bash

  forge__review_ref() { printf '!%s\n' "$1"; }
}

@test "releases__release_notes_between: no commit between the refs is No changes." {
  git__commit_text() { :; }

  run releases__release_notes_between 0.65.0 origin/main t
  assert_success
  assert_output "No changes."
}

@test "releases__release_notes_between: the reviews the span names, grouped and rendered under today's date" {
  git__commit_text() {
    echo "git__commit_text $1" >&2
    printf 'Merge branch x into main\nSee merge request org/tool!7\n'
  }
  forge__code_review_refs() {
    echo "forge__code_review_refs $1" >&2
    printf '7\n'
  }
  releases__fetch_review_metadata() {
    echo "releases__fetch_review_metadata $(json_of "$1") $2" >&2
    printf '[{"review_number":"7","title":"Fix the thing","author":"blizz","labels":["fix"]}]\n'
  }
  git__changed_lines() {
    echo "git__changed_lines $2 $3" >&2
    @copy "$1" ''
  }
  areas__load_areas_config() { :; }

  run --separate-stderr releases__release_notes_between 0.65.0 origin/main t
  assert_success
  assert_output --partial "Released on"
  assert_output --partial "## Features"
  assert_output --partial "Fix the thing (!7) @blizz"
  assert_stderr --partial "git__commit_text 0.65.0..origin/main"
  assert_stderr --partial "git__changed_lines 0.65.0..origin/main ^Release-Record:"
  assert_stderr --partial "forge__code_review_refs Merge branch x into main"
  assert_stderr --partial 'releases__fetch_review_metadata ["7"] t'
}

@test "releases__release_notes_between: a span that names no review reads neither its changed lines nor the areas" {
  git__commit_text() { printf 'chore: release 0.66.0-dev.91\nRelease-Record: 0.66.0-dev.91\n'; }
  forge__code_review_refs() { :; }
  git__changed_lines() { echo "git should not have been asked for the changed lines" >&2; return 1; }
  areas__load_areas_config() { echo "the areas should not have been loaded" >&2; return 1; }

  run releases__release_notes_between 0.65.0 origin/main t
  assert_success
  assert_line --index 0 --regexp '^Released on '
  refute_output --partial "##"
}

@test "releases__reviews_named: each review once, in the order the text first names them" {
  forge__code_review_refs() { printf '15\n12\n15\n9\n'; }

  run releases__reviews_named "some commit text"
  assert_success
  assert_struct '["15","12","9"]'
}

@test "releases__reviews_named: text naming no review is the empty array" {
  forge__code_review_refs() { :; }

  run releases__reviews_named "chore: release 1.2.3"
  assert_success
  assert_struct '[]'
}

@test "releases__release_notes_date: names the month, the day with its suffix and the year" {
  run releases__release_notes_date
  assert_success
  assert_output --regexp '^[A-Z][a-z]+ [0-9]+(st|nd|rd|th), [0-9]{4} '
}
