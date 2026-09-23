#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/hats/api.sh"
}

# A label under Linear's `hat` group, as get-issue returns it.
grouped_label() {
  @obj '.name' "$1" '.parent' "$(@obj '.name' 'hat')"
}

# A label under Linear's `role` group, the group's older name.
role_grouped_label() {
  @obj '.name' "$1" '.parent' "$(@obj '.name' 'role')"
}

# A label outside any group.
plain_label() {
  @obj '.name' "$1"
}

# An issue carrying the given label objects.
issue_with() {
  __issue_with__labels="$(@arr)"
  for label in "$@"; do
    __issue_with__labels="$(@push "$__issue_with__labels" "$label")"
  done
  @obj '.identifier' 'OPS-1' '.labels' "$(@obj '.nodes' "$__issue_with__labels")"
}

issues_of() {
  __issues_of__issues="$(@arr)"
  for issue in "$@"; do
    __issues_of__issues="$(@push "$__issues_of__issues" "$issue")"
  done
  printf '%s\n' "$__issues_of__issues"
}

@test "hats__of_issue: the label under the hat group, and only that one" {
  run hats__of_issue "$(issue_with "$(plain_label 'deep-work')" "$(grouped_label 'platform')")"
  assert_success
  assert_equal "$(@compact "$output")" '["platform"]'
}

@test "hats__of_issue: a label under the role group is a hat too" {
  run hats__of_issue "$(issue_with "$(role_grouped_label 'ktlo')")"
  assert_success
  assert_equal "$(@compact "$output")" '["ktlo"]'
}

@test "hats__of_issue: a label named like a hat outside the groups is not a hat" {
  run hats__of_issue "$(issue_with "$(plain_label 'platform')")"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "hats__of_issue: an issue with no labels has no hat" {
  run hats__of_issue "$(@obj '.identifier' 'OPS-1')"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "hats__hat_for_issues: one issue, one hat" {
  run hats__hat_for_issues "$(issues_of "$(issue_with "$(grouped_label 'ktlo')")")"
  assert_success
  assert_output "ktlo"
}

@test "hats__hat_for_issues: issues agreeing on a hat name it" {
  run hats__hat_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'platform')")" \
    "$(issue_with "$(role_grouped_label 'platform')")")"
  assert_success
  assert_output "platform"
}

@test "hats__hat_for_issues: issues naming different hats are unknown" {
  run hats__hat_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'platform')")" \
    "$(issue_with "$(grouped_label 'bizdev')")")"
  assert_success
  assert_output "unknown"
}

@test "hats__hat_for_issues: an issue without a hat does not vote" {
  run hats__hat_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'product')")" \
    "$(issue_with "$(plain_label 'deep-work')")")"
  assert_success
  assert_output "product"
}

@test "hats__hat_for_issues: no hats at all is unknown" {
  run hats__hat_for_issues "$(issues_of "$(issue_with "$(plain_label 'deep-work')")")"
  assert_success
  assert_output "unknown"
}

@test "hats__hat_for_issues: no issues is unknown" {
  run hats__hat_for_issues "$(@arr)"
  assert_success
  assert_output "unknown"
}

@test "hats__hat_label: prefixes the hat" {
  run hats__hat_label "$(issues_of "$(issue_with "$(grouped_label 'marketing')")")"
  assert_success
  assert_output "hat/marketing"
}

@test "hats__hat_label: no issues is hat/unknown" {
  run hats__hat_label "$(@arr)"
  assert_success
  assert_output "hat/unknown"
}

@test "hats__hat_labels_among: keeps the hat/* and role/* names and drops the rest" {
  run hats__hat_labels_among "$(@arr 'area/cli' 'hat/ktlo' 'type/fix' 'role/ktlo' 'hat/unknown')"
  assert_success
  assert_equal "$(@compact "$output")" '["hat/ktlo","role/ktlo","hat/unknown"]'
}
