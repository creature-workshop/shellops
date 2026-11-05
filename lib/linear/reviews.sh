#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh"

: <<'MODULE'
Judging the code reviews that a Linear issue links to, so that a caller can
tell whether the issue's work has merged.

An issue's attachments are URLs. Some of them are the pages of code reviews
on this forge. This module picks those out, asks the forge what state each
review is in, and reads the states together as one verdict:

  finished      every review has merged
  left_alone    a review is still open, or the issue links to no review on
                this forge
  for_a_person  no review is open, but one was closed without merging, or
                the forge did not answer for one

The verdict is a fact about the reviews. What to do about it is the
caller's decision: the action that moves issues to Done applies its own
policy on top.

The module is separate from lib/linear/api.sh because that module talks to
Linear, and this one only reads what Linear answered and asks the forge
about it.
MODULE

: <<'PUB_CONST'
The three verdicts linear__reviews__verdict can give an issue.
PUB_CONST
@enum linear__reviews__VERDICT FINISHED LEFT_ALONE FOR_A_PERSON

: <<'CONST'
The state word for a code review the forge refuses to answer for, because it
was deleted or the token cannot see it. The forge's own states are the three
forge__REVIEW_STATE words.
CONST
__linear__reviews__UNANSWERED="unknown"

: <<'PUB_FUN'
Judges an issue's attachments in one call: prints the verdict, the refs of
the reviews that have merged, and each other review with its state. The
forge is asked with the options $2.

  linear__reviews__judgement "$attachments" "$forge_options"
    -> {"verdict": "for_a_person", "merged": ["org/tool!7"],
        "unmerged": [{"ref": "org/tool!5", "state": "closed"}]}

Usage: linear__reviews__judgement "$attachments" "$forge_options"
PUB_FUN
linear__reviews__judgement() {
  __linear__reviews__judgement__links="$(linear__reviews__links "$1")"
  __linear__reviews__judgement__reviews="$(linear__reviews__states "$__linear__reviews__judgement__links" "$2")"

  @obj \
    '.verdict' "$(linear__reviews__verdict "$__linear__reviews__judgement__reviews")" \
    '.merged' "$(__linear__reviews__merged_refs "$__linear__reviews__judgement__reviews")" \
    '.unmerged' "$(__linear__reviews__unmerged "$__linear__reviews__judgement__reviews")"
}

: <<'PUB_FUN'
Prints the code reviews on this forge that the attachments $1, a struct
array of {url}, link to, each once, as a struct array of
{owner, repo, review_number, ref}. A link to anything else, or to another
host, is left out.

  linear__reviews__links '[{"url": "https://gitlab.example.com/org/tool/-/merge_requests/7"}]'
    -> [{"owner": "org", "repo": "tool", "review_number": 7, "ref": "org/tool!7"}]

Usage: linear__reviews__links "$attachments"
PUB_FUN
linear__reviews__links() {
  __linear__reviews__links__urls="$(@pluck "$1" '.url')"
  __linear__reviews__links__links="$(@reduce __linear__reviews__collect_link "$__linear__reviews__links__urls" "$(@arr)")"

  @unique "$__linear__reviews__links__links"
}

: <<'FUN'
@reduce callback: the links so far, plus the code review the wrapped URL $2
points at on this forge, when it points at one.
FUN
__linear__reviews__collect_link() {
  __linear__reviews__collect_link__url="$(@unwrap "$2")"
  __linear__reviews__collect_link__link="$(__linear__reviews__link "$__linear__reviews__collect_link__url")"
  if ! @defined "$__linear__reviews__collect_link__link"; then
    println "$1"
    return 0
  fi

  @push "$1" "$__linear__reviews__collect_link__link"
}

: <<'FUN'
Prints the code review the URL $1 points at on this forge, as
{owner, repo, review_number, ref}, and nothing for any other URL. The ref is
the review's number under its repository, written as the forge writes it in
prose, for example org/tool!7 on GitLab.

  __linear__reviews__link https://gitlab.example.com/org/tool/-/merge_requests/7#note_1
    -> {"owner": "org", "repo": "tool", "review_number": 7, "ref": "org/tool!7"}

Usage: __linear__reviews__link "$url"
FUN
__linear__reviews__link() {
  __linear__reviews__link__review="$(forge__review_from_url "$1")"
  if ! @defined "$__linear__reviews__link__review"; then
    return 0
  fi

  @let "$__linear__reviews__link__review" __linear__reviews__link__ owner repo review_number
  __linear__reviews__link__number="$(forge__review_ref "$__linear__reviews__link__review_number")"
  @set "$__linear__reviews__link__review" \
    '.ref' "${__linear__reviews__link__owner}/${__linear__reviews__link__repo}${__linear__reviews__link__number}"
  @unlet __linear__reviews__link__ owner repo review_number
}

: <<'PUB_FUN'
Asks the forge for the state of each code review in $1, as
linear__reviews__links prints them, and prints a struct array of
{ref, state}: merged, open or closed, or unknown for a review the forge
refuses to answer for. The forge is asked with the options $2.

Usage: linear__reviews__states "$links" "$forge_options"
PUB_FUN
linear__reviews__states() {
  @map __linear__reviews__with_state "$1" "$2"
}

: <<'FUN'
@map callback: the code review $1 as {ref, state}, with the state the forge
reports when asked with the options $2.
FUN
__linear__reviews__with_state() {
  @obj \
    '.ref' "$(@get "$1" '.ref')" \
    '.state' "$(__linear__reviews__state "$1" "$2")"
}

: <<'FUN'
Prints the state the forge reports the code review $1 in: merged, open or
closed. Prints unknown when the forge refuses the review, because it was
deleted or the token cannot see it, and leaves the forge's own error line
in the log to say which. The forge is asked with the options $2.

Usage: __linear__reviews__state "$link" "$forge_options"
FUN
__linear__reviews__state() {
  @let "$1" __linear__reviews__state__ owner repo review_number
  __linear__reviews__state__options="$(@set "$2" \
    '.owner' "$__linear__reviews__state__owner" \
    '.repo' "$__linear__reviews__state__repo" \
    '.review_number' "$__linear__reviews__state__review_number"
  )"
  @unlet __linear__reviews__state__ owner repo review_number

  __linear__reviews__state__review="$(forge__get_review "$__linear__reviews__state__options")" || {
    println "$__linear__reviews__UNANSWERED"
    return 0
  }
  __linear__reviews__state__state="$(forge__review_state "$__linear__reviews__state__review")"
  if ! @defined "$__linear__reviews__state__state"; then
    println "$__linear__reviews__UNANSWERED"
    return 0
  fi

  println "$__linear__reviews__state__state"
}

: <<'PUB_FUN'
Prints the verdict the reviews $1, as linear__reviews__states prints them,
give their issue, as one of the linear__reviews__VERDICT words: finished
when every review is merged; left_alone when one is still open, or when
there are none; for_a_person otherwise, when none is open but one was
closed without merging or is unknown.

Usage: linear__reviews__verdict "$reviews"
PUB_FUN
linear__reviews__verdict() {
  if @empty "$1" || @is_true "$(@any __linear__reviews__is_open "$1")"; then
    println "$linear__reviews__VERDICT_LEFT_ALONE"
  elif @is_true "$(@all __linear__reviews__is_merged "$1")"; then
    println "$linear__reviews__VERDICT_FINISHED"
  else
    println "$linear__reviews__VERDICT_FOR_A_PERSON"
  fi
}

: <<'FUN'
@any callback: succeeds when the code review $1 is still open.
FUN
__linear__reviews__is_open() {
  [ "$(@get "$1" '.state')" = "$forge__REVIEW_STATE_OPEN" ]
}

: <<'FUN'
@all callback: succeeds when the code review $1 has merged.
FUN
__linear__reviews__is_merged() {
  [ "$(@get "$1" '.state')" = "$forge__REVIEW_STATE_MERGED" ]
}

: <<'FUN'
Prints the refs of the reviews in $1 that have merged, as a struct array.

Usage: __linear__reviews__merged_refs "$reviews"
FUN
__linear__reviews__merged_refs() {
  __linear__reviews__merged_refs__merged="$(@filter "$1" ".state == \"$forge__REVIEW_STATE_MERGED\"")"

  @pluck "$__linear__reviews__merged_refs__merged" '.ref'
}

: <<'FUN'
Prints the reviews in $1 that have not merged, with their states, as a
struct array of {ref, state}.

Usage: __linear__reviews__unmerged "$reviews"
FUN
__linear__reviews__unmerged() {
  @filter "$1" ".state != \"$forge__REVIEW_STATE_MERGED\""
}
