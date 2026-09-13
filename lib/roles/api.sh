#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

:<<'DOC'
Roles: which lane owns a piece of work. A role is a kernelle-soft concept, not
a Linear or forge one, and this module is the one place its two spellings
meet: on a Linear issue it is a label under the `role` group, on a code review
it is a role/* label. A code review may spell the lane hat/* instead, and the
two prefixes name the same lane.

Nothing here talks to either service. It reads issues already fetched and
prints label names, so an action decides when to look and what to do with the
answer.
DOC

import "$SHELLOPS_DIR/lib/structs/api.sh"

__roles__GROUP="role"
__roles__PREFIX="role/"
__roles__HAT_PREFIX="hat/"
__roles__UNKNOWN="unknown"

:<<'DOC'
Prints the roles an issue carries, as a struct array: the names of its labels
under the `role` group. Usually one or none. A label named like a role but
outside the group is some other label and is not listed.

  roles_of_issue "$issue"  ->  ["platform"]

Usage: roles_of_issue "$issue"
DOC
roles_of_issue() {
  __roles_of_issue__labels="$(@get "$1" '.labels.nodes' "$(@arr)")"
  __roles_of_issue__grouped="$(
    @filter "$__roles_of_issue__labels" ".parent.name == \"$__roles__GROUP\""
  )"

  @pluck "$__roles_of_issue__grouped" '.name'
}

:<<'DOC'
Prints the one role the issues agree on, or "unknown" when there is no such
role: no issues, none of them carrying a role, or two of them naming
different roles. An issue with no role does not vote, so a ticket mentioned
in passing does not blank the role the work's own ticket names.

  role_for_issues "$issues"  ->  platform

Usage: role_for_issues "$issues"
DOC
role_for_issues() {
  __role_for_issues__roles="$(
    @reduce __roles__add_issue_roles "$1" "$(@arr)"
  )"
  __role_for_issues__distinct="$(@unique "$__role_for_issues__roles")"
  if [ "$(@len "$__role_for_issues__distinct")" -ne 1 ]; then
    printf '%s\n' "$__roles__UNKNOWN"
    return 0
  fi

  __role_for_issues__only="$(@first "$__role_for_issues__distinct")"

  @unwrap "$__role_for_issues__only"
}

:<<'DOC'
@reduce callback: the roles so far plus one more issue's.

  $1 roles so far   $2 the issue
DOC
__roles__add_issue_roles() {
  __roles__add_issue_roles__roles="$(roles_of_issue "$2")"

  @concat "$1" "$__roles__add_issue_roles__roles"
}

:<<'DOC'
Prints the role/* label a code review referencing the issues should carry.

  role_label "$issues"  ->  role/platform

Usage: role_label "$issues"
DOC
role_label() {
  __role_label__role="$(role_for_issues "$1")"

  printf '%s%s\n' "$__roles__PREFIX" "$__role_label__role"
}

:<<'DOC'
Prints the lane labels among a code review's label names, the role/* and the
hat/* ones, as a struct array, so a caller can count them or take off the
ones that no longer apply.

  role_labels_among '["area/cli","role/ktlo","hat/ktlo"]'  ->  ["role/ktlo","hat/ktlo"]

Usage: role_labels_among "$labels"
DOC
role_labels_among() {
  @filter "$1" "startswith(\"$__roles__PREFIX\") or startswith(\"$__roles__HAT_PREFIX\")"
}
