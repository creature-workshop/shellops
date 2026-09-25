#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/linear/api.sh" \
  "$SHELLOPS_DIR/lib/linear/refs.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/forge/managed_comment.sh"

:<<'MODULE'
Which Linear issues a code review names, and what Linear knows about them.

A mention is a mention: every identifier in the title, the description, the
head branch name, or a comment as its author wrote it, on the conversation or
on a line of the diff, counts, and nothing here weighs whether it deserves
to. The one comment left out is the prompt linear/sync-refs maintains, which
is a projection of this set and would pin an identifier the author had since
removed.
MODULE

__linear__mentions__PROMPT_MARKER="<!-- shellops:linear-prompt -->"

:<<'PUB_FUN'
Prints the marker the Linear prompt comment opens with.

Usage: linear__prompt_marker
PUB_FUN
linear__prompt_marker() {
  printf '%s\n' "$__linear__mentions__PROMPT_MARKER"
}

:<<'PUB_FUN'
Prints the branch the code review is merging, as the runner names it, and
nothing outside a code-review pipeline.

Usage: linear__review_head_branch
PUB_FUN
linear__review_head_branch() {
  printf '%s\n' "${GITHUB_HEAD_REF:-${CI_MERGE_REQUEST_SOURCE_BRANCH_NAME:-}}"
}

:<<'PUB_FUN'
Prints the issue IDs the code review names, as a canonical struct array, and
an empty array when TEAM_KEY is empty: without a team no text can name an
issue.

  linear__review_mentions "$review" "$comments" "OPS"  ->  ["OPS-10","OPS-51"]

Usage: linear__review_mentions "$review" "$comments" "$team_key"
PUB_FUN
linear__review_mentions() {
  if ! @defined "$3"; then
    @arr
    return 0
  fi

  __linear__review_mentions__texts="$(__linear__mentions__sources "$1" "$2")"

  linear__mentions_in_texts "$__linear__review_mentions__texts" "$3"
}

:<<'FUN'
Prints every text on the code review a mention can appear in, as a struct
array: its title, its description, the head branch name, and each comment as
its author wrote it, the prompt comment left out.
FUN
__linear__mentions__sources() {
  @let "$1" __linear__mentions__sources__ title body
  __linear__mentions__sources__branch="$(linear__review_head_branch)"
  __linear__mentions__sources__comments="$(__linear__mentions__comment_bodies "$2")"

  __linear__mentions__sources__review="$(@arr \
    "$__linear__mentions__sources__title" \
    "$__linear__mentions__sources__body" \
    "$__linear__mentions__sources__branch"
  )"

  @concat "$__linear__mentions__sources__review" "$__linear__mentions__sources__comments"
  __linear__mentions__sources__status=$?
  @unlet __linear__mentions__sources__ title body
  return "$__linear__mentions__sources__status"
}

__linear__mentions__comment_bodies() {
  @reduce __linear__mentions__add_authored_body "$1" "$(@arr)"
}

:<<'FUN'
@reduce callback: the bodies so far plus one comment's, as its author wrote
it. The prompt comment adds nothing.
FUN
__linear__mentions__add_authored_body() {
  if forge__is_managed_comment "$2" "$__linear__mentions__PROMPT_MARKER"; then
    printf '%s\n' "$1"
    return 0
  fi

  __linear__mentions__add_authored_body__body="$(forge__comment_authored_body "$2")"

  @push "$1" "$__linear__mentions__add_authored_body__body"
}

:<<'PUB_FUN'
Prints the issues Linear knows about among the mentioned identifiers, and an
empty array when nothing can be asked: no LINEAR_API_KEY, no team, or no
mentions. An identifier Linear will not answer for is left out.

Usage: linear__resolve_mentions "$mentioned" "$team_key"
PUB_FUN
linear__resolve_mentions() {
  if ! @defined "${LINEAR_API_KEY:-}" || ! @defined "$2"; then
    @arr
    return 0
  fi
  if [ "$(@len "$1")" -eq 0 ]; then
    @arr
    return 0
  fi

  __linear__resolve_mentions__options="$(linear__key_options)"

  linear__get_issues "$1" "$__linear__resolve_mentions__options"
}

:<<'PUB_FUN'
Prints Linear options carrying the key from the environment.

Usage: linear__key_options
PUB_FUN
linear__key_options() {
  @obj '.token' "${LINEAR_API_KEY:-}"
}
