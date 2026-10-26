#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/linear/api.sh" \
  "$SHELLOPS_DIR/lib/linear/refs.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/forge/managed_comment.sh"

:<<'MODULE'
Which Linear issues a code review names, where and how, and what Linear knows
about them.

Every identifier in the title, the description, the head branch name, a
commit message, or a comment as its author wrote it, on the conversation or
on a line of the diff, is a record: the id, where it was named and how, as
linear__mention_records reads them. Nothing here weighs whether a record
closes the issue; linear__mention_closes does, for the action that closes
and the panel that promises alike. The one comment left out is the prompt
linear/sync-refs maintains, which is a projection of this set and would pin
an identifier the author had since removed.
MODULE

__linear__mentions__PROMPT_MARKER="<!-- shellops:linear-prompt -->"

:<<'PUB_FUN'
Prints the marker the Linear prompt comment opens with.

Usage: linear__prompt_marker
PUB_FUN
linear__prompt_marker() {
  println "$__linear__mentions__PROMPT_MARKER"
}

:<<'PUB_FUN'
Prints the branch the code review is merging, as the runner names it, and
nothing outside a code-review pipeline.

Usage: linear__review_head_branch
PUB_FUN
linear__review_head_branch() {
  println "${GITHUB_HEAD_REF:-${CI_MERGE_REQUEST_SOURCE_BRANCH_NAME:-}}"
}

:<<'PUB_FUN'
Prints one record per mention on the code review, {id, where, how}, as a
struct array, and an empty array when TEAM_KEY is empty: without a team no
text can name an issue. The title, the description and the head branch name
are read from REVIEW. COMMENTS are the conversation and THREADS the comments
in threads on the diff, each read as its author wrote it, the prompt comment
left out. COMMITS are commit message texts, a struct array of strings.

  linear__review_mention_records "$review" "$comments" "$threads" "$commits" "OPS"
    -> [{"id": "OPS-10", "where": "title", "how": "mention"}, ...]

Usage: linear__review_mention_records "$review" "$comments" "$threads" "$commits" "$team_key"
PUB_FUN
linear__review_mention_records() {
  if ! @defined "$5"; then
    @arr
    return 0
  fi

  @let "$1" __linear__review_mention_records__ title body
  __linear__review_mention_records__branch="$(linear__review_head_branch)"
  __linear__review_mention_records__titled="$(linear__mention_records "$__linear__review_mention_records__title" "$linear__refs__WHERE_TITLE" "$5")"
  __linear__review_mention_records__described="$(linear__mention_records "$__linear__review_mention_records__body" "$linear__refs__WHERE_DESCRIPTION" "$5")"
  __linear__review_mention_records__branched="$(linear__mention_records "$__linear__review_mention_records__branch" "$linear__refs__WHERE_BRANCH" "$5")"
  __linear__review_mention_records__commented="$(__linear__mentions__comment_records "$2" "$linear__refs__WHERE_COMMENT" "$5")"
  __linear__review_mention_records__threaded="$(__linear__mentions__comment_records "$3" "$linear__refs__WHERE_THREAD" "$5")"
  __linear__review_mention_records__committed="$(linear__mention_records_in_texts "$4" "$linear__refs__WHERE_COMMIT" "$5")"
  @unlet __linear__review_mention_records__ title body

  __linear__review_mention_records__records="$(@concat "$__linear__review_mention_records__titled" "$__linear__review_mention_records__described")"
  __linear__review_mention_records__records="$(@concat "$__linear__review_mention_records__records" "$__linear__review_mention_records__branched")"
  __linear__review_mention_records__records="$(@concat "$__linear__review_mention_records__records" "$__linear__review_mention_records__committed")"
  __linear__review_mention_records__records="$(@concat "$__linear__review_mention_records__records" "$__linear__review_mention_records__commented")"

  @concat "$__linear__review_mention_records__records" "$__linear__review_mention_records__threaded"
}

:<<'PUB_FUN'
Prints the issue IDs the code review names in its title, its description, its
head branch name and COMMENTS, as a canonical struct array: the ids of
linear__review_mention_records, with no threads and no commits read.

  linear__review_mentions "$review" "$comments" "OPS"  ->  ["OPS-10","OPS-51"]

Usage: linear__review_mentions "$review" "$comments" "$team_key"
PUB_FUN
linear__review_mentions() {
  __linear__review_mentions__none="$(@arr)"
  __linear__review_mentions__records="$(
    linear__review_mention_records "$1" "$2" "$__linear__review_mentions__none" "$__linear__review_mentions__none" "$3"
  )"

  linear__mentioned_ids "$__linear__review_mentions__records"
}

:<<'FUN'
Prints the records of every comment in COMMENTS, each read as its author
wrote it and placed at WHERE. The prompt comment adds nothing.

Usage: __linear__mentions__comment_records "$comments" comment "$team_key"
FUN
__linear__mentions__comment_records() {
  @reduce __linear__mentions__add_comment_records "$1" "$(@arr)" "$2" "$3"
}

:<<'FUN'
@reduce callback: the records so far plus one comment's, as its author wrote
it, at $3 for team $4. The prompt comment adds nothing.
FUN
__linear__mentions__add_comment_records() {
  if forge__is_managed_comment "$2" "$__linear__mentions__PROMPT_MARKER"; then
    println "$1"
    return 0
  fi

  __linear__mentions__add_comment_records__body="$(forge__comment_authored_body "$2")"
  __linear__mentions__add_comment_records__records="$(
    linear__mention_records "$__linear__mentions__add_comment_records__body" "$3" "$4"
  )"

  @concat "$1" "$__linear__mentions__add_comment_records__records"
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
