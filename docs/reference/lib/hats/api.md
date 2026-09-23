# lib/hats/api.sh (module)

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

## Public functions

### `hats__of_issue`

Prints the hats an issue carries, as a struct array: the names of its labels
under the `hat` group, or under the `role` group. Usually one or none. A
label named like a hat but outside either group is some other label and is
not listed.

  hats__of_issue "$issue"  ->  ["platform"]

Usage: hats__of_issue "$issue"

### `hats__hat_for_issues`

Prints the one hat the issues agree on, or "unknown" when there is no such
hat: no issues, none of them carrying a hat, or two of them naming different
hats. An issue with no hat does not vote, so a ticket mentioned in passing
does not blank the hat the work's own ticket names.

  hats__hat_for_issues "$issues"  ->  platform

Usage: hats__hat_for_issues "$issues"

### `hats__hat_label`

Prints the hat/* label a code review referencing the issues should carry.

  hats__hat_label "$issues"  ->  hat/platform

Usage: hats__hat_label "$issues"

### `hats__hat_labels_among`

Prints the lane labels among a code review's label names, the hat/* and the
role/* ones, as a struct array, so a caller can count them or take off the
ones that no longer apply.

  hats__hat_labels_among '["area/cli","hat/ktlo","role/ktlo"]'  ->  ["hat/ktlo","role/ktlo"]

Usage: hats__hat_labels_among "$labels"

## Private functions

- `__hats__add_issue_hats`

