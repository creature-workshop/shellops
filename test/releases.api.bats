#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/setup.bash
  load helpers/releases.bash

  # The review reference is the forge's spelling (test/forge.api.bats covers
  # each forge's); here it is GitLab's, standing in for the dispatch.
  # shellcheck disable=SC2317
  forge__review_ref() { printf '!%s\n' "$1"; }
}

@test "releases__load_release_config: returns consumer config when file exists" {
  run releases__load_release_config
  assert_success

  local default_group
  @get default_group "$output" '.default_group'
  assert_equal "$default_group" "Uncategorized"
}

@test "releases__load_release_config: falls back to default when consumer config is missing" {
  __releases__CONFIG_FILE="/nonexistent/releases.json"

  run --separate-stderr releases__load_release_config
  assert_success
  assert_stderr -p "using default"

  local default_group
  @get default_group "$output" '.default_group'
  assert_equal "$default_group" "Support"
}

@test "releases__load_release_config: fallback output is valid JSON with expected structure" {
  __releases__CONFIG_FILE="/nonexistent/releases.json"

  run --separate-stderr releases__load_release_config
  assert_success

  local group_count skip_count
  @get at1 "$output" '.groups'
  @len group_count "$at1"
  @get at2 "$output" '.skip'
  @len skip_count "$at2"

  assert_equal "$group_count" "4"
  assert_equal "$skip_count" "1"
}

@test "releases__should_skip_pr: returns true when PR has a skip label" {
  local pr_labels='["fix", "ignore-me"]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_pr "$pr_labels" "$skip_labels")" true
}

@test "releases__should_skip_pr: returns false when PR has no skip labels" {
  local pr_labels='["fix", "feature"]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_pr "$pr_labels" "$skip_labels")" false
}

@test "releases__should_skip_pr: returns false when PR has empty labels" {
  local pr_labels='[]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_pr "$pr_labels" "$skip_labels")" false
}

@test "releases__should_skip_pr: returns false when skip_labels is empty" {
  local pr_labels='["fix", "urgent"]'
  local skip_labels='[]'

  assert_equal "$(releases__should_skip_pr "$pr_labels" "$skip_labels")" false
}

@test "releases__find_matching_group: matches first group by priority" {
  local pr_labels='["fix", "urgent"]'
  local groups
  @get groups "$(releases__load_release_config)" '.groups'

  run releases__find_matching_group "$pr_labels" "$groups"
  assert_success

  local header
  @get header "$output" '.header'
  assert_equal "$header" "Critical"
}

@test "releases__find_matching_group: matches second group when no first-group labels" {
  local pr_labels='["fix"]'
  local groups
  @get groups "$(releases__load_release_config)" '.groups'

  run releases__find_matching_group "$pr_labels" "$groups"
  assert_success

  local header
  @get header "$output" '.header'
  assert_equal "$header" "Features"
}

@test "releases__find_matching_group: returns null when no group matches" {
  local pr_labels='["unrecognized"]'
  local groups
  @get groups "$(releases__load_release_config)" '.groups'

  run releases__find_matching_group "$pr_labels" "$groups"
  assert_success
  assert_output "null"
}

@test "releases__get_inline_labels: strips matched group and skip labels" {
  local pr_labels='["urgent", "godot", "ignore-me"]'
  local matched_labels='["urgent"]'
  local skip_labels='["ignore-me"]'

  run releases__get_inline_labels "$pr_labels" "$matched_labels" "$skip_labels"
  assert_success
  assert_struct '["godot"]'
}

@test "releases__get_inline_labels: returns empty when all labels are excluded" {
  local pr_labels='["fix"]'
  local matched_labels='["fix"]'
  local skip_labels='["ignore-me"]'

  run releases__get_inline_labels "$pr_labels" "$matched_labels" "$skip_labels"
  assert_success
  assert_struct '[]'
}

@test "releases__get_inline_labels: preserves all labels when none are excluded" {
  local pr_labels='["godot", "parser"]'
  local matched_labels='[]'
  local skip_labels='[]'

  run releases__get_inline_labels "$pr_labels" "$matched_labels" "$skip_labels"
  assert_success
  assert_struct '["godot","parser"]'
}

@test "releases__create_empty_groups: creates empty buckets for all groups including default" {
  local config groups default_group result
  config="$(releases__load_release_config)"
  @get groups "$config" '.groups'
  @get default_group "$config" '.default_group'

  result="$(releases__create_empty_groups "$groups" "$default_group")"

  @get at3 "$result" '.Critical'
  assert_equal "$(json_of "$at3")"      '[]'
  @get at4 "$result" '.Features'
  assert_equal "$(json_of "$at4")"      '[]'
  @get at5 "$result" '.Maintenance'
  assert_equal "$(json_of "$at5")"   '[]'
  @get at6 "$result" '.Uncategorized'
  assert_equal "$(json_of "$at6")" '[]'
}

@test "releases__create_empty_groups: default_group gets its own bucket when not a group header" {
  local groups='[{"header":"Alpha","labels":["a"]},{"header":"Beta","labels":["b"]}]'
  local default_group="Overflow"

  local result
  result="$(releases__create_empty_groups "$groups" "$default_group")"

  @get at7 "$result" '.Alpha'
  assert_equal "$(json_of "$at7")"    '[]'
  @get at8 "$result" '.Beta'
  assert_equal "$(json_of "$at8")"     '[]'
  @get at9 "$result" '.Overflow'
  assert_equal "$(json_of "$at9")" '[]'
  @len at10 "$result"
  assert_equal "$at10"             "3"
}

make_pr() {
  local review_number="$1" title="$2" author="$3"
  shift 3
  local labels
  labels="$(printf '%s\n' "$@" | jq -R . | jq -sc .)"
  @set __make_pr__out "{}" \
    '.review_number' "$review_number" \
    '.title' "$title" \
    '.author' "$author" \
    '.labels' "$labels"
  println "$__make_pr__out"
}

@test "releases__group_prs: PR with first-group label lands in Critical" {
  local prs pr
  pr="$(make_pr 1 "Hotfix" "dev" "urgent")"
  @push prs "[]" "$pr"

  local result entries
  result="$(releases__group_prs "$prs")"
  @get entries "$result" '.Critical'

  @len at11 "$entries"
  assert_equal "$at11" "1"
  @get at12 "$(jq -c '.[0]' <<< "$entries")" '.title'
  assert_equal "$at12" "Hotfix"
}

@test "releases__group_prs: PR with second-group label lands in Features" {
  local prs pr
  pr="$(make_pr 2 "Fix crash" "dev" "fix")"
  @push prs "[]" "$pr"

  local result entries
  result="$(releases__group_prs "$prs")"
  @get entries "$result" '.Features'

  @len at13 "$entries"
  assert_equal "$at13" "1"
  @get at14 "$(jq -c '.[0]' <<< "$entries")" '.title'
  assert_equal "$at14" "Fix crash"
}

@test "releases__group_prs: PR with labels in two groups lands in higher-priority group" {
  local prs pr
  pr="$(make_pr 3 "Urgent fix" "dev" "urgent" "fix")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_prs "$prs")"

  @get at15 "$result" '.Critical'
  @len at16 "$at15"
  assert_equal "$at16" "1"
  @get at17 "$result" '.Features'
  @len at18 "$at17"
  assert_equal "$at18" "0"
}

@test "releases__group_prs: PR with skip label is excluded entirely" {
  local prs pr
  pr="$(make_pr 4 "Hidden change" "dev" "ignore-me" "fix")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_prs "$prs")"

  @get at19 "$result" '.Critical'
  @len at20 "$at19"
  assert_equal "$at20"      "0"
  @get at21 "$result" '.Features'
  @len at22 "$at21"
  assert_equal "$at22"      "0"
  @get at23 "$result" '.Maintenance'
  @len at24 "$at23"
  assert_equal "$at24"   "0"
  @get at25 "$result" '.Uncategorized'
  @len at26 "$at25"
  assert_equal "$at26" "0"
}

@test "releases__group_prs: PR with no recognized labels lands in default group" {
  local prs pr
  pr="$(make_pr 5 "Random change" "dev" "unrecognized")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_prs "$prs")"

  @get at27 "$result" '.Uncategorized'
  @len at28 "$at27"
  assert_equal "$at28" "1"
}

@test "releases__group_prs: extra labels are preserved as inline labels" {
  local prs pr
  pr="$(make_pr 6 "Godot fix" "dev" "fix" "godot")"
  @push prs "[]" "$pr"

  local result entry inline_labels
  result="$(releases__group_prs "$prs")"
  entry="$(jq -c '.Features[0]' <<< "$result")"
  inline_labels="$(jq -c '.inline_labels' <<< "$entry")"

  assert_equal "$(json_of "$inline_labels")" '["godot"]'
}

@test "releases__group_prs: multiple PRs distribute across groups correctly" {
  local prs
  prs="[]"
  @push prs "$prs" "$(make_pr 1 "Rollback"    "a" "rollback")"
  @push prs "$prs" "$(make_pr 2 "New feature"  "b" "feature")"
  @push prs "$prs" "$(make_pr 3 "Update deps"  "c" "deps")"
  @push prs "$prs" "$(make_pr 4 "Random"       "d" "misc")"
  @push prs "$prs" "$(make_pr 5 "Hidden"       "e" "ignore-me")"

  local result
  result="$(releases__group_prs "$prs")"

  @get at29 "$result" '.Critical'
  @len at30 "$at29"
  assert_equal "$at30"      "1"
  @get at31 "$result" '.Features'
  @len at32 "$at31"
  assert_equal "$at32"      "1"
  @get at33 "$result" '.Maintenance'
  @len at34 "$at33"
  assert_equal "$at34"   "1"
  @get at35 "$result" '.Uncategorized'
  @len at36 "$at35"
  assert_equal "$at36" "1"
}

@test "releases__format_bullet: formats with inline labels" {
  local entry
  @set entry "{}" \
    '.title' "Fix crash" \
    '.review_number' "42" \
    '.author' "dev" \
    '.inline_labels' '["godot", "parser"]'

  run releases__format_bullet "$entry"
  assert_success
  # shellcheck disable=SC2016
  assert_output '`godot` `parser` Fix crash (!42) @dev'
}

@test "releases__format_bullet: formats without inline labels" {
  local entry
  @set entry "{}" \
    '.title' "Fix crash" \
    '.review_number' "42" \
    '.author' "dev" \
    '.inline_labels' '[]'

  run releases__format_bullet "$entry"
  assert_success
  assert_output "Fix crash (!42) @dev"
}

@test "releases__build_release_doc: empty groups are omitted" {
  local grouped
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' '[]' \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15")"
  run markdown__render "$doc"

  assert_line --index 0 "Released on 2025-01-15"
  refute_line --index 1 --regexp '##'
}

@test "releases__build_release_doc: non-empty groups get h2 headers and bullet lists" {
  local pr grouped
  @set pr "{}" \
    '.title' "New feature" \
    '.review_number' "10" \
    '.author' "dev" \
    '.inline_labels' '[]'
  @push at37 "[]" "$pr"
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' "$at37" \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15")"
  run --keep-empty-lines markdown__render "$doc"

  assert_line --index 0 "Released on 2025-01-15"
  assert_line --index 1 ""
  assert_line --index 2 "## Features"
  assert_line --index 3 "- New feature (!10) @dev"
}

@test "releases__build_release_doc: multiple groups render in priority order" {
  local critical_pr feature_pr grouped
  @set critical_pr "{}" \
    '.title' "Urgent fix" \
    '.review_number' "1" \
    '.author' "alice" \
    '.inline_labels' '[]'
  @set feature_pr "{}" \
    '.title' "New widget" \
    '.review_number' "2" \
    '.author' "bob" \
    '.inline_labels' '[]'
  @push at38 "[]" "$critical_pr"
  @push at39 "[]" "$feature_pr"
  @set grouped "{}" \
    '.Critical' "$at38" \
    '.Features' "$at39" \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-06-01")"
  run --keep-empty-lines markdown__render "$doc"

  assert_line --index 0 "Released on 2025-06-01"
  assert_line --index 2 "## Critical"
  assert_line --index 3 "- Urgent fix (!1) @alice"
  assert_line --index 5 "## Features"
  assert_line --index 6 "- New widget (!2) @bob"
}

@test "releases__build_release_doc: date string appears at top" {
  local grouped
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' '[]' \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "March 4, 2026")"
  run markdown__render "$doc"

  assert_line --index 0 "Released on March 4, 2026"
}

@test "releases__fetch_review: returns null for null review_number" {
  run releases__fetch_review "null" "fake-token"
  assert_success
  assert_output "null"
}

@test "releases__fetch_review: returns null for empty review_number" {
  run releases__fetch_review "" "fake-token"
  assert_success
  assert_output "null"
}

@test "releases__fetch_review: treats 0 as a valid review_number" {
  # shellcheck disable=SC2317
  forge__get_review() {
    echo '{"title":"Zero PR","user":{"login":"bot"},"labels":[]}'
  }

  run releases__fetch_review "0" "fake-token"
  assert_success
  @get at40 "$output" '.review_number'
  assert_equal "$at40" "0"
  @get at41 "$output" '.title'
  assert_equal "$at41"     "Zero PR"
}

@test "releases__fetch_review: returns normalized PR object from API response" {
  # shellcheck disable=SC2317
  forge__get_review() {
    echo '{
      "title": "Add feature",
      "user": {"login": "alice"},
      "labels": [{"name": "enhancement"}, {"name": "godot"}]
    }'
  }

  run releases__fetch_review "42" "fake-token"
  assert_success

  @get at42 "$output" '.review_number'
  assert_equal "$at42" "42"
  @get at43 "$output" '.title'
  assert_equal "$at43"     "Add feature"
  @get at44 "$output" '.author'
  assert_equal "$at44"    "alice"
  assert_equal "$(jq -c '.labels' <<< "$output")" '["enhancement","godot"]'
}

@test "releases__fetch_review_metadata: reads every review number off the forge, a quoted element unquoted" {
  forge__get_review() {
    local args="$1"
    local review_number
    @get review_number "$args" '.review_number'

    case "$review_number" in
      10) echo '{"title":"Feature A","user":{"login":"alice"},"labels":[{"name":"enhancement"}]}' ;;
      20) echo '{"title":"Fix B","user":{"login":"bob"},"labels":[{"name":"bug"}]}' ;;
      *)  echo "unexpected review number: $review_number" >&2; return 1 ;;
    esac
  }

  run releases__fetch_review_metadata '["10","20"]' "fake-token"
  assert_success

  local count
  @len count "$output"
  assert_equal "$count" "2"

  local first second
  first="$(jq -c '.[0]' <<< "$output")"
  second="$(jq -c '.[1]' <<< "$output")"

  @get at45 "$first" '.review_number'
  assert_equal "$at45" "10"
  @get at46 "$first" '.title'
  assert_equal "$at46"     "Feature A"
  @get at47 "$first" '.author'
  assert_equal "$at47"    "alice"

  @get at48 "$second" '.review_number'
  assert_equal "$at48" "20"
  @get at49 "$second" '.title'
  assert_equal "$at49"     "Fix B"
  @get at50 "$second" '.author'
  assert_equal "$at50"    "bob"
}
