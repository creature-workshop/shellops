#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/hats/api.sh"
}

# A label under Linear's `hat` group, as get-issue returns it.
grouped_label() {
  @obj __grouped_label__obj_1 '.name' 'hat'
  @obj __grouped_label__out '.name' "$1" '.parent' "$__grouped_label__obj_1"
  println "$__grouped_label__out"
}

# A label under Linear's `role` group, the group's older name.
role_grouped_label() {
  @obj __role_grouped_label__obj_2 '.name' 'role'
  @obj __role_grouped_label__out '.name' "$1" '.parent' "$__role_grouped_label__obj_2"
  println "$__role_grouped_label__out"
}

# A label outside any group.
plain_label() {
  @obj __plain_label__out '.name' "$1"
  println "$__plain_label__out"
}

# An issue carrying the given label objects.
issue_with() {
  @arr __issue_with__labels
  for label in "$@"; do
    @push __issue_with__labels "$__issue_with__labels" "$label"
  done
  @obj __issue_with__obj_3 '.nodes' "$__issue_with__labels"
  @obj __issue_with__out '.identifier' 'OPS-1' '.labels' "$__issue_with__obj_3"
  println "$__issue_with__out"
}

issues_of() {
  @arr __issues_of__issues
  for issue in "$@"; do
    @push __issues_of__issues "$__issues_of__issues" "$issue"
  done
  printf '%s\n' "$__issues_of__issues"
}

@test "hats__of_issue: the label under the hat group, and only that one" {
  run hats__of_issue "$(issue_with "$(plain_label 'deep-work')" "$(grouped_label 'platform')")"
  assert_success
  assert_equal "$(json_of "$output")" '["platform"]'

}

@test "hats__of_issue: a label under the role group is a hat too" {
  run hats__of_issue "$(issue_with "$(role_grouped_label 'ktlo')")"
  assert_success
  assert_equal "$(json_of "$output")" '["ktlo"]'

}

@test "hats__of_issue: a label named like a hat outside the groups is not a hat" {
  run hats__of_issue "$(issue_with "$(plain_label 'platform')")"
  assert_success
  @len at4 "$output"
  assert_equal "$at4" 0
}

@test "hats__of_issue: an issue with no labels has no hat" {
  @obj at5 '.identifier' 'OPS-1'
  run hats__of_issue "$at5"
  assert_success
  @len at6 "$output"
  assert_equal "$at6" 0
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
  @arr at7
  run hats__hat_for_issues "$at7"
  assert_success
  assert_output "unknown"
}

@test "hats__hat_label: prefixes the hat" {
  run hats__hat_label "$(issues_of "$(issue_with "$(grouped_label 'marketing')")")"
  assert_success
  assert_output "hat/marketing"
}

@test "hats__hat_label: no issues is hat/unknown" {
  @arr at8
  run hats__hat_label "$at8"
  assert_success
  assert_output "hat/unknown"
}

@test "hats__hat_labels_among: keeps the hat/* and role/* names and drops the rest" {
  @arr at9 'area/cli' 'hat/ktlo' 'type/fix' 'role/ktlo' 'hat/unknown'
  run hats__hat_labels_among "$at9"
  assert_success
  assert_equal "$(json_of "$output")" '["hat/ktlo","role/ktlo","hat/unknown"]'

}
