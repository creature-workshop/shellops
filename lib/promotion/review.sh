#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh"

: <<'MODULE'
The code review of a promotion: the branch it is opened from, and which code
reviews are promotions. `ops promote` opens one with a single empty commit,
on a branch named for the version, with the label that plans the version. It
changes no file and names no ticket.
MODULE

# CONST: What the name of a promotion's branch starts with.
__promotion__review__BRANCH_PREFIX='promote/'

: <<'PUB_FUN'
Prints the branch the promotion to <version> is opened from. The version is
in the name because the merge guard reads a promotion's version off its
branch.

  promotion__review__branch 1.2.0-alpha.1  ->  promote/1.2.0-alpha.1

Usage: promotion__review__branch <version>
PUB_FUN
promotion__review__branch() {
  printf '%s%s\n' "$__promotion__review__BRANCH_PREFIX" "$1"
}

: <<'PUB_FUN'
Answers in the variable <result> whether the code review <review> is a
promotion. <review> is what forge__get_review prints. It is a promotion when
all three hold: its branch is one promotion__review__branch names, it has
the label release/promote or release/stable, and the forge counts no changed
file. A review the forge gives no count for is not a promotion.

  promotion__review__is_promotion yes '{"head":"promote/1.2.0","changed_files":0,"labels":[{"name":"release/stable"}]}'  ->  yes=true
  promotion__review__is_promotion yes '{"head":"promote/1.2.0","changed_files":2,"labels":[{"name":"release/stable"}]}'  ->  yes=false
  promotion__review__is_promotion yes '{"head":"fix/a-bug","changed_files":0,"labels":[{"name":"release/stable"}]}'      ->  yes=false

Usage: promotion__review__is_promotion <result> <review>
PUB_FUN
promotion__review__is_promotion() {
  __promotion__review__has_the_branch __promotion__review__is_promotion__branch "$2"
  __promotion__review__plans_a_version __promotion__review__is_promotion__plans "$2"
  __promotion__review__changes_no_file __promotion__review__is_promotion__empty "$2"

  if @is_true "$__promotion__review__is_promotion__branch" \
    && @is_true "$__promotion__review__is_promotion__plans" \
    && @is_true "$__promotion__review__is_promotion__empty"; then
    @true "$1"
  else
    @false "$1"
  fi
}

: <<'FUN'
Answers in the variable $1 whether the branch of the code review $2 is one
promotion__review__branch names.
FUN
__promotion__review__has_the_branch() {
  forge__review_branch __promotion__review__has_the_branch__branch "$2"
  @succeeds "$1" [ "${__promotion__review__has_the_branch__branch#"$__promotion__review__BRANCH_PREFIX"}" != "$__promotion__review__has_the_branch__branch" ]
}

: <<'FUN'
Answers in the variable $1 whether the code review $2 has a label that plans
a version: release/promote or release/stable.
FUN
__promotion__review__plans_a_version() {
  @arr __promotion__review__plans_a_version__none
  @get __promotion__review__plans_a_version__labels "$2" '.labels' "$__promotion__review__plans_a_version__none"
  @pluck __promotion__review__plans_a_version__names "$__promotion__review__plans_a_version__labels" '.name'
  @arr __promotion__review__plans_a_version__plans release/promote release/stable
  @intersect __promotion__review__plans_a_version__shared "$__promotion__review__plans_a_version__names" "$__promotion__review__plans_a_version__plans"
  @len __promotion__review__plans_a_version__count "$__promotion__review__plans_a_version__shared"
  @succeeds "$1" [ "$__promotion__review__plans_a_version__count" -gt 0 ]
}

: <<'FUN'
Answers in the variable $1 whether the forge counts no changed file for the
code review $2. False when the review has no count.
FUN
__promotion__review__changes_no_file() {
  @get __promotion__review__changes_no_file__count "$2" '.changed_files' ''
  @succeeds "$1" [ "$__promotion__review__changes_no_file__count" = 0 ]
}
