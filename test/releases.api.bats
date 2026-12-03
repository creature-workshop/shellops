#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031  # a verb assigns the variable named first, which shellcheck reads as a change local to the test

setup() {
  load helpers/setup.bash
  load helpers/releases.bash

  # The review reference is the forge's spelling (test/forge.api.bats covers
  # each forge's); here it is GitLab's, standing in for the dispatch.
  # shellcheck disable=SC2317
  forge__review_ref() { printf '!%s\n' "$1"; }
  # shellcheck disable=SC2317
  forge__review_noun() { @copy "$1" 'merge request'; }
  # The repository of these tests declares no areas, unless a test says so.
  # shellcheck disable=SC2317
  areas__load_areas_config() { :; }

  NO_CHANGES=''
}

@test "releases__load_release_config: a repository's config is merged over the default grouping" {
  __releases__DEFAULT_CONFIG="$SHELLOPS_DIR/schema/releases.default.json"

  run releases__load_release_config
  assert_success

  local group_count default_group
  assert_equal "$(text_at "$output" '.groups[0].header')" "Breaking Changes"
  @get default_group "$output" '.default_group'
  assert_equal "$default_group" "Uncategorized"
  group_count="$(count_at "$output" '.groups')"
  last="$(text_at "$output" ".groups[$((group_count - 1))].header")"
  assert_equal "$last" "Critical"
}

@test "releases__load_release_config: returns consumer config when file exists" {
  run releases__load_release_config
  assert_success

  local default_group
  @get default_group "$output" '.default_group'
  assert_equal "$default_group" "Uncategorized"
}

@test "releases__load_release_config: a repository without a config gets the default grouping, with no warning" {
  __releases__CONFIG_ROOT="/nonexistent"
  __releases__DEFAULT_CONFIG="$SHELLOPS_DIR/schema/releases.default.json"

  run --separate-stderr releases__load_release_config
  assert_success
  assert_equal "$stderr" ""

  local default_group skip_count
  @get default_group "$output" '.default_group'
  assert_equal "$default_group" "Other"
  @get skip "$output" '.skip'
  @len skip_count "$skip"
  assert_equal "$skip_count" "3"
}

@test "releases__load_release_config: the default grouping has one header for each type/ label of the base labels" {
  local base config groups types expected
  base="$(cat "$SHELLOPS_DIR/schema/labels.base.json")"
  config="$(cat "$SHELLOPS_DIR/schema/releases.default.json")"
  groups="$(text_at "$config" .groups)"
  types="$(key_names "$base" .type.items)"
  expected="type/$(printf '%s' "$types" | sed 's|,|,type/|g')"

  assert_equal "$(count_at "$groups")" "$(count_at "$base" .type.items)"
  assert_equal "$(sorted_join "$(plucked "$groups" '.labels[0]')" ,)" "$expected"
}

# Prints the config that merge_config.awk makes of the default config $1 and
# the repository's config $2.
merged_config() {
  @run_awk __merged_config__out "$SHELLOPS_DIR/lib/releases/merge_config.awk" "$1" --with "$2"
  println "$__merged_config__out"
}

MERGE_DEFAULT='{"groups":[{"header":"Features","labels":["type/feature"]},{"header":"Fixes","labels":["type/fix"]},{"header":"Chores","labels":["type/chore"]}],"skip":["release/stable"],"default_group":"Other"}'

@test "merge_config.awk: a group that lists two types puts them under one header, where the first of them was" {
  run merged_config "$MERGE_DEFAULT" '{"groups":[{"header":"Development","labels":["type/fix","type/feature"]}]}'
  assert_success
  assert_struct '{"groups":[{"header":"Development","labels":["type/fix","type/feature"]},{"header":"Chores","labels":["type/chore"]}],"skip":["release/stable"],"default_group":"Other"}'
}

@test "merge_config.awk: a group with one type and a new header changes the header in place" {
  run merged_config "$MERGE_DEFAULT" '{"groups":[{"header":"Housekeeping","labels":["type/chore"]}]}'
  assert_success
  assert_struct '{"groups":[{"header":"Features","labels":["type/feature"]},{"header":"Fixes","labels":["type/fix"]},{"header":"Housekeeping","labels":["type/chore"]}],"skip":["release/stable"],"default_group":"Other"}'
}

@test "merge_config.awk: a group for the repository's own labels goes after the default groups" {
  run merged_config "$MERGE_DEFAULT" '{"groups":[{"header":"Client work","labels":["client/acme"]}]}'
  assert_success
  assert_struct '{"groups":[{"header":"Features","labels":["type/feature"]},{"header":"Fixes","labels":["type/fix"]},{"header":"Chores","labels":["type/chore"]},{"header":"Client work","labels":["client/acme"]}],"skip":["release/stable"],"default_group":"Other"}'
}

@test "merge_config.awk: a group with a header the default has adds its labels to that group" {
  run merged_config "$MERGE_DEFAULT" '{"groups":[{"header":"Fixes","labels":["type/chore","bug"]}]}'
  assert_success
  assert_struct '{"groups":[{"header":"Features","labels":["type/feature"]},{"header":"Fixes","labels":["type/fix","type/chore","bug"]}],"skip":["release/stable"],"default_group":"Other"}'
}

@test "merge_config.awk: the repository's skip labels are added once, and its default_group is used" {
  run merged_config "$MERGE_DEFAULT" '{"skip":["release/stable","internal"],"default_group":"Misc"}'
  assert_success
  assert_struct '{"groups":[{"header":"Features","labels":["type/feature"]},{"header":"Fixes","labels":["type/fix"]},{"header":"Chores","labels":["type/chore"]}],"skip":["release/stable","internal"],"default_group":"Misc"}'
}

@test "releases__should_skip_code_review: returns true when the code review has a skip label" {
  local pr_labels='["fix", "ignore-me"]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_code_review "$pr_labels" "$skip_labels")" true
}

@test "releases__should_skip_code_review: returns false when the code review has no skip labels" {
  local pr_labels='["fix", "feature"]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_code_review "$pr_labels" "$skip_labels")" false
}

@test "releases__should_skip_code_review: returns false when the code review has empty labels" {
  local pr_labels='[]'
  local skip_labels='["ignore-me"]'

  assert_equal "$(releases__should_skip_code_review "$pr_labels" "$skip_labels")" false
}

@test "releases__should_skip_code_review: returns false when skip_labels is empty" {
  local pr_labels='["fix", "urgent"]'
  local skip_labels='[]'

  assert_equal "$(releases__should_skip_code_review "$pr_labels" "$skip_labels")" false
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

@test "releases__get_inline_labels: keeps a label that puts the review in a group, and leaves out the skip labels" {
  local pr_labels='["urgent", "godot", "ignore-me"]'
  local skip_labels='["ignore-me"]'

  run releases__get_inline_labels "$pr_labels" "$skip_labels"
  assert_success
  assert_struct '["urgent","godot"]'
}

@test "releases__get_inline_labels: leaves out area labels and lane labels" {
  local pr_labels='["godot", "area/lib.forge", "hat/platform", "role/ktlo"]'

  run releases__get_inline_labels "$pr_labels" '[]'
  assert_success
  assert_struct '["godot"]'
}

@test "releases__get_inline_labels: returns empty when all labels are excluded" {
  local pr_labels='["ignore-me", "area/cli"]'
  local skip_labels='["ignore-me"]'

  run releases__get_inline_labels "$pr_labels" "$skip_labels"
  assert_success
  assert_struct '[]'
}

@test "releases__get_inline_labels: preserves all labels when none are excluded" {
  local pr_labels='["godot", "parser"]'
  local skip_labels='[]'

  run releases__get_inline_labels "$pr_labels" "$skip_labels"
  assert_success
  assert_struct '["godot","parser"]'
}

@test "releases__create_empty_groups: creates empty buckets for all groups including default" {
  local config groups default_group result
  config="$(releases__load_release_config)"
  @get groups "$config" '.groups'
  @get default_group "$config" '.default_group'

  result="$(releases__create_empty_groups "$groups" "$default_group")"

  @get critical "$result" '.Critical'
  assert_equal "$(json_of "$critical")"      '[]'
  @get features "$result" '.Features'
  assert_equal "$(json_of "$features")"      '[]'
  @get maintenance "$result" '.Maintenance'
  assert_equal "$(json_of "$maintenance")"   '[]'
  @get uncategorized "$result" '.Uncategorized'
  assert_equal "$(json_of "$uncategorized")" '[]'
}

@test "releases__create_empty_groups: default_group gets its own bucket when not a group header" {
  local groups='[{"header":"Alpha","labels":["a"]},{"header":"Beta","labels":["b"]}]'
  local default_group="Overflow"

  local result
  result="$(releases__create_empty_groups "$groups" "$default_group")"

  @get alpha "$result" '.Alpha'
  assert_equal "$(json_of "$alpha")"    '[]'
  @get beta "$result" '.Beta'
  assert_equal "$(json_of "$beta")"     '[]'
  @get overflow "$result" '.Overflow'
  assert_equal "$(json_of "$overflow")" '[]'
  @len count "$result"
  assert_equal "$count"             "3"
}

make_pr() {
  local review_number="$1" title="$2" author="$3"
  shift 3
  local labels
  @split labels "$(printf '%s\n' "$@")"
  @set __make_pr__out "{}" \
    '.review_number' "$review_number" \
    '.title' "$title" \
    '.author' "$author" \
    '.labels' "$labels"
  println "$__make_pr__out"
}

@test "releases__group_code_reviews: a code review with a first-group label lands in Critical" {
  local prs pr
  pr="$(make_pr 1 "Hotfix" "dev" "urgent")"
  @push prs "[]" "$pr"

  local result entries
  result="$(releases__group_code_reviews "$prs")"
  @get entries "$result" '.Critical'

  @len count "$entries"
  assert_equal "$count" "1"
  @get title "$(json_at "$entries" '.[0]')" '.title'
  assert_equal "$title" "Hotfix"
}

@test "releases__group_code_reviews: a code review with a second-group label lands in Features" {
  local prs pr
  pr="$(make_pr 2 "Fix crash" "dev" "fix")"
  @push prs "[]" "$pr"

  local result entries
  result="$(releases__group_code_reviews "$prs")"
  @get entries "$result" '.Features'

  @len count "$entries"
  assert_equal "$count" "1"
  @get title "$(json_at "$entries" '.[0]')" '.title'
  assert_equal "$title" "Fix crash"
}

@test "releases__group_code_reviews: a code review with labels in two groups lands in the higher-priority group" {
  local prs pr
  pr="$(make_pr 3 "Urgent fix" "dev" "urgent" "fix")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_code_reviews "$prs")"

  @get critical "$result" '.Critical'
  @len count "$critical"
  assert_equal "$count" "1"
  @get features "$result" '.Features'
  @len count "$features"
  assert_equal "$count" "0"
}

@test "releases__group_code_reviews: a code review with a skip label is excluded entirely" {
  local prs pr
  pr="$(make_pr 4 "Hidden change" "dev" "ignore-me" "fix")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_code_reviews "$prs")"

  @get critical "$result" '.Critical'
  @len count "$critical"
  assert_equal "$count"      "0"
  @get features "$result" '.Features'
  @len count "$features"
  assert_equal "$count"      "0"
  @get maintenance "$result" '.Maintenance'
  @len count "$maintenance"
  assert_equal "$count"   "0"
  @get uncategorized "$result" '.Uncategorized'
  @len count "$uncategorized"
  assert_equal "$count" "0"
}

@test "releases__group_code_reviews: a code review with no recognized labels lands in the default group" {
  local prs pr
  pr="$(make_pr 5 "Random change" "dev" "unrecognized")"
  @push prs "[]" "$pr"

  local result
  result="$(releases__group_code_reviews "$prs")"

  @get uncategorized "$result" '.Uncategorized'
  @len count "$uncategorized"
  assert_equal "$count" "1"
}

@test "releases__group_code_reviews: the label that groups a review and its extra labels are both inline labels" {
  local prs pr
  pr="$(make_pr 6 "Godot fix" "dev" "fix" "godot")"
  @push prs "[]" "$pr"

  local result entry inline_labels
  result="$(releases__group_code_reviews "$prs")"
  entry="$(json_at "$result" '.Features[0]')"
  inline_labels="$(json_at "$entry" .inline_labels)"

  assert_equal "$(json_of "$inline_labels")" '["fix","godot"]'
}

@test "releases__group_code_reviews: several code reviews distribute across groups correctly" {
  local prs
  prs="[]"
  @push prs "$prs" "$(make_pr 1 "Rollback"    "a" "rollback")"
  @push prs "$prs" "$(make_pr 2 "New feature"  "b" "feature")"
  @push prs "$prs" "$(make_pr 3 "Update deps"  "c" "deps")"
  @push prs "$prs" "$(make_pr 4 "Random"       "d" "misc")"
  @push prs "$prs" "$(make_pr 5 "Hidden"       "e" "ignore-me")"

  local result
  result="$(releases__group_code_reviews "$prs")"

  @get critical "$result" '.Critical'
  @len count "$critical"
  assert_equal "$count"      "1"
  @get features "$result" '.Features'
  @len count "$features"
  assert_equal "$count"      "1"
  @get maintenance "$result" '.Maintenance'
  @len count "$maintenance"
  assert_equal "$count"   "1"
  @get uncategorized "$result" '.Uncategorized'
  @len count "$uncategorized"
  assert_equal "$count" "1"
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

@test "releases__format_bullet: a review with a byline has it in place of the mention" {
  local entry='{"title":"Fix crash","review_number":"42","author":"dev","byline":"by dev","inline_labels":[]}'

  run releases__format_bullet "$entry"
  assert_success
  assert_output "Fix crash (!42) by dev"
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
  doc="$(releases__build_release_doc "$grouped" "2025-01-15" "$NO_CHANGES")"
  run markdown__render "$doc"

  assert_line --index 0 "Released on 2025-01-15"
  refute_line --index 1 --regexp '##'
}

@test "releases__build_release_doc: the default group has a section after the groups when no group has its header" {
  local grouped='{"Critical":[],"Features":[{"title":"Add a flag","review_number":"7","author":"dev","inline_labels":[]}],"Maintenance":[],"Uncategorized":[{"title":"Tidy up","review_number":"8","author":"dev","inline_labels":[]}]}'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15" "$NO_CHANGES")"
  run markdown__render "$doc"

  assert_output --partial "## Features"
  assert_output --partial "## Uncategorized"
  assert_output --partial "Tidy up (!8) @dev"
  [[ "$output" == *"## Features"*"## Uncategorized"* ]]
}

@test "releases__grouped_entries: prints the entries of every group as one array" {
  run printing releases__grouped_entries '{"Critical":[{"title":"a"}],"Features":[],"Maintenance":[{"title":"b"},{"title":"c"}]}'
  assert_success
  assert_struct '[{"title":"a"},{"title":"b"},{"title":"c"}]'
}

@test "releases__build_release_doc: adds an Areas affected section with the table of the entries' areas, the changed lines counted by the areas the repository declares" {
  # shellcheck disable=SC2317
  areas__load_areas_config() {
    printf '%s\n' '{"areas":{"cli":{"source":"cli"},"lib":{"source":"lib","areas":{"forge":{"source":"lib/forge"}}}}}'
  }
  local changed
  changed="$(printf '4\t0\tcli/promote\n12\t3\tlib/forge/api.sh\n1\t1\tREADME.md')"

  local grouped
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' '[{"title":"New feature","review_number":"10","author":"dev","labels":["area/cli","area/lib.forge"],"inline_labels":[]}]' \
    '.Maintenance' '[{"title":"Tidy","review_number":"11","author":"dev","labels":["area/lib.forge"],"inline_labels":[]}]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15" "$changed")"
  run --keep-empty-lines markdown__render "$doc"

  assert_line "## Areas affected"
  assert_line "Area         MRs    Changes    Heatmap"
  assert_line "cli            1     +4  -0    ████░░░░░░░░░░░░░░░░"
  assert_line "lib            2    +12  -3    ██████████████░░░░░░"
  assert_line "└── forge      2    +12  -3    ██████████████░░░░░░"
  assert_line "Total          2    +17  -4    ████████████████████"
}

@test "releases__build_release_doc: has no Areas affected section when no entry has an area label" {
  local grouped
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' '[{"title":"New feature","review_number":"10","author":"dev","labels":["type/feature"],"inline_labels":[]}]' \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15" "$NO_CHANGES")"
  run markdown__render "$doc"

  refute_output --partial "Areas affected"
}

@test "releases__build_release_doc: non-empty groups get h2 headers and bullet lists" {
  local pr grouped
  @set pr "{}" \
    '.title' "New feature" \
    '.review_number' "10" \
    '.author' "dev" \
    '.inline_labels' '[]'
  @push features "[]" "$pr"
  @set grouped "{}" \
    '.Critical' '[]' \
    '.Features' "$features" \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-01-15" "$NO_CHANGES")"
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
  @push critical "[]" "$critical_pr"
  @push features "[]" "$feature_pr"
  @set grouped "{}" \
    '.Critical' "$critical" \
    '.Features' "$features" \
    '.Maintenance' '[]'

  local doc
  doc="$(releases__build_release_doc "$grouped" "2025-06-01" "$NO_CHANGES")"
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
  doc="$(releases__build_release_doc "$grouped" "March 4, 2026" "$NO_CHANGES")"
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
  @get review_number "$output" '.review_number'
  assert_equal "$review_number" "0"
  @get title "$output" '.title'
  assert_equal "$title"     "Zero PR"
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

  @get review_number "$output" '.review_number'
  assert_equal "$review_number" "42"
  @get title "$output" '.title'
  assert_equal "$title"     "Add feature"
  @get author "$output" '.author'
  assert_equal "$author"    "alice"
  assert_equal "$(json_at "$output" .labels)" '["enhancement","godot"]'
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
  first="$(json_at "$output" '.[0]')"
  second="$(json_at "$output" '.[1]')"

  @get first_review_number "$first" '.review_number'
  assert_equal "$first_review_number" "10"
  @get title "$first" '.title'
  assert_equal "$title"     "Feature A"
  @get author "$first" '.author'
  assert_equal "$author"    "alice"

  @get second_review_number "$second" '.review_number'
  assert_equal "$second_review_number" "20"
  @get second_title "$second" '.title'
  assert_equal "$second_title"     "Fix B"
  @get second_author "$second" '.author'
  assert_equal "$second_author"    "bob"
}
