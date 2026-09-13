#!/usr/bin/env bats

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/roles/api.sh"
}

# A label under Linear's `role` group, as get-issue returns it.
grouped_label() {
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

@test "roles_of_issue: the label under the role group, and only that one" {
  run roles_of_issue "$(issue_with "$(plain_label 'deep-work')" "$(grouped_label 'platform')")"
  assert_success
  assert_equal "$(@compact "$output")" '["platform"]'
}

@test "roles_of_issue: a label named like a role outside the group is not a role" {
  run roles_of_issue "$(issue_with "$(plain_label 'platform')")"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "roles_of_issue: an issue with no labels has no role" {
  run roles_of_issue "$(@obj '.identifier' 'OPS-1')"
  assert_success
  assert_equal "$(@len "$output")" 0
}

@test "role_for_issues: one issue, one role" {
  run role_for_issues "$(issues_of "$(issue_with "$(grouped_label 'ktlo')")")"
  assert_success
  assert_output "ktlo"
}

@test "role_for_issues: issues agreeing on a role name it" {
  run role_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'platform')")" \
    "$(issue_with "$(grouped_label 'platform')")")"
  assert_success
  assert_output "platform"
}

@test "role_for_issues: issues naming different roles are unknown" {
  run role_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'platform')")" \
    "$(issue_with "$(grouped_label 'bizdev')")")"
  assert_success
  assert_output "unknown"
}

@test "role_for_issues: an issue without a role does not vote" {
  run role_for_issues "$(issues_of \
    "$(issue_with "$(grouped_label 'product')")" \
    "$(issue_with "$(plain_label 'deep-work')")")"
  assert_success
  assert_output "product"
}

@test "role_for_issues: no roles at all is unknown" {
  run role_for_issues "$(issues_of "$(issue_with "$(plain_label 'deep-work')")")"
  assert_success
  assert_output "unknown"
}

@test "role_for_issues: no issues is unknown" {
  run role_for_issues "$(@arr)"
  assert_success
  assert_output "unknown"
}

@test "role_label: prefixes the role" {
  run role_label "$(issues_of "$(issue_with "$(grouped_label 'marketing')")")"
  assert_success
  assert_output "role/marketing"
}

@test "role_label: no issues is role/unknown" {
  run role_label "$(@arr)"
  assert_success
  assert_output "role/unknown"
}

@test "role_labels_among: keeps the role/* and hat/* names and drops the rest" {
  run role_labels_among "$(@arr 'area/cli' 'role/ktlo' 'type/fix' 'hat/ktlo' 'role/unknown')"
  assert_success
  assert_equal "$(@compact "$output")" '["role/ktlo","hat/ktlo","role/unknown"]'
}
