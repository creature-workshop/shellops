#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

:<<'MODULE'
Hats: which lane owns a piece of work. A hat is a creature-workshop concept, not
a Linear or forge one, and this module is the one place its two spellings
meet: on a Linear issue it is a label under the `hat` group, on a code review
it is a hat/* label.

Both spellings have an older form this module still reads: a Linear label
group named `role`, and a role/* label on a code review. It writes only the
hat form.

Nothing here talks to either service. It reads issues already fetched and
prints label names, so an action decides when to look and what to do with the
answer.
MODULE

import "$SHELLOPS_DIR/lib/structs/api.sh"

__hats__GROUP="hat"
__hats__ROLE_GROUP="role"
__hats__PREFIX="hat/"
__hats__ROLE_PREFIX="role/"
__hats__UNKNOWN="unknown"

:<<'PUB_FUN'
Prints the hats an issue carries, as a struct array: the names of its labels
under the `hat` group, or under the `role` group. Usually one or none. A
label named like a hat but outside either group is some other label and is
not listed.

  hats__of_issue "$issue"  ->  ["platform"]

Usage: hats__of_issue "$issue"
PUB_FUN
hats__of_issue() {
  __hats__of_issue__labels="$(@get "$1" '.labels.nodes' "$(@arr)")"
  __hats__of_issue__grouped="$(
    @filter "$__hats__of_issue__labels" \
      ".parent.name == \"$__hats__GROUP\" or .parent.name == \"$__hats__ROLE_GROUP\""
  )"

  @pluck "$__hats__of_issue__grouped" '.name'
}

:<<'PUB_FUN'
Prints the one hat the issues agree on, or "unknown" when there is no such
hat: no issues, none of them carrying a hat, or two of them naming different
hats. An issue with no hat does not vote, so a ticket mentioned in passing
does not blank the hat the work's own ticket names.

  hats__hat_for_issues "$issues"  ->  platform

Usage: hats__hat_for_issues "$issues"
PUB_FUN
hats__hat_for_issues() {
  __hats__hat_for_issues__hats="$(
    @reduce __hats__add_issue_hats "$1" "$(@arr)"
  )"
  __hats__hat_for_issues__distinct="$(@unique "$__hats__hat_for_issues__hats")"
  if [ "$(@len "$__hats__hat_for_issues__distinct")" -ne 1 ]; then
    printf '%s\n' "$__hats__UNKNOWN"
    return 0
  fi

  __hats__hat_for_issues__only="$(@first "$__hats__hat_for_issues__distinct")"

  @unwrap "$__hats__hat_for_issues__only"
}

:<<'FUN'
@reduce callback: the hats so far plus one more issue's.

  $1 hats so far   $2 the issue
FUN
__hats__add_issue_hats() {
  __hats__add_issue_hats__hats="$(hats__of_issue "$2")"

  @concat "$1" "$__hats__add_issue_hats__hats"
}

:<<'PUB_FUN'
Prints the hat/* label a code review referencing the issues should carry.

  hats__hat_label "$issues"  ->  hat/platform

Usage: hats__hat_label "$issues"
PUB_FUN
hats__hat_label() {
  __hats__hat_label__hat="$(hats__hat_for_issues "$1")"

  printf '%s%s\n' "$__hats__PREFIX" "$__hats__hat_label__hat"
}

:<<'PUB_FUN'
Prints the lane labels among a code review's label names, the hat/* and the
role/* ones, as a struct array, so a caller can count them or take off the
ones that no longer apply.

  hats__hat_labels_among '["area/cli","hat/ktlo","role/ktlo"]'  ->  ["hat/ktlo","role/ktlo"]

Usage: hats__hat_labels_among "$labels"
PUB_FUN
hats__hat_labels_among() {
  @filter "$1" "startswith(\"$__hats__PREFIX\") or startswith(\"$__hats__ROLE_PREFIX\")"
}
