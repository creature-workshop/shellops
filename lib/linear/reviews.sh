#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh"

: <<'MODULE'
Judging the code reviews attached to a Linear issue: which of the issue's
attachments link to a code review on this forge, the state the forge reports
each one in, and the verdict they give the issue together.

Separate from lib/linear/api.sh because that module talks to Linear and this
one reads what Linear answered against the forge. Separate from the action
that moves issues because the verdict is a fact about the reviews, and what
to do with it is the action's policy.
MODULE

: <<'PUB_CONST'
What the code reviews of one issue say about it: every one merged; one of
them still open, or none of them on this forge, so the issue is left alone;
or none open and one closed without merging or unanswered, so a person reads
it.
PUB_CONST
@enum linear__reviews__VERDICT FINISHED LEFT_ALONE FOR_A_PERSON

: <<'CONST'
The word for a code review the forge does not answer for, one deleted or out
of the token's reach, beside the three states forge__review_state reports.
CONST
__linear__reviews__UNANSWERED="unknown"

: <<'PUB_FUN'
Prints what the code reviews the attachments $1 link to on this forge say
about their issue: the verdict, the refs of the merged ones and the state of
each of the others. The forge is asked with the options $2.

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
    '.merged' "$(linear__reviews__merged_refs "$__linear__reviews__judgement__reviews")" \
    '.unmerged' "$(linear__reviews__unmerged "$__linear__reviews__judgement__reviews")"
}

: <<'PUB_FUN'
Prints the code reviews the attachments $1 link to on this forge, as a struct
array of {owner, repo, review_number, ref}, each code review once. A link to
anything else, or to another host, is not among them.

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
@reduce callback: adds the code review the URL $2 points at on this forge to
the array $1, and leaves the array as it is for any other URL.
FUN
__linear__reviews__collect_link() {
  __linear__reviews__collect_link__url="$(@unwrap "$2")"
  __linear__reviews__collect_link__link="$(linear__reviews__link "$__linear__reviews__collect_link__url")"
  if ! @defined "$__linear__reviews__collect_link__link"; then
    println "$1"
    return 0
  fi

  @push "$1" "$__linear__reviews__collect_link__link"
}

: <<'PUB_FUN'
Prints the code review the URL $1 points at on this forge, as
{owner, repo, review_number, ref}, and nothing for any other URL. The ref is
the review under its repository, written as the forge writes it in prose.

  linear__reviews__link https://gitlab.example.com/org/tool/-/merge_requests/7#note_1
    -> {"owner": "org", "repo": "tool", "review_number": 7, "ref": "org/tool!7"}

Usage: linear__reviews__link "$url"
PUB_FUN
linear__reviews__link() {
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
Prints the code reviews $1, {owner, repo, review_number, ref} each, with the
state the forge reports each one in, as a struct array of {ref, state}. The
forge is asked with the options $2.

Usage: linear__reviews__states "$links" "$forge_options"
PUB_FUN
linear__reviews__states() {
  @map __linear__reviews__with_state "$1" "$2"
}

: <<'FUN'
@map callback: prints the code review $1 with the state the forge reports it
in, as {ref, state}.
FUN
__linear__reviews__with_state() {
  @obj \
    '.ref' "$(@get "$1" '.ref')" \
    '.state' "$(linear__reviews__state "$1" "$2")"
}

: <<'PUB_FUN'
Prints the state the forge reports the code review $1 in: open, merged or
closed. A code review the forge does not answer for, one deleted or out of
the token's reach, is unknown, and the forge's own error line says which.

Usage: linear__reviews__state "$link" "$forge_options"
PUB_FUN
linear__reviews__state() {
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
Prints the verdict the code reviews $1, {ref, state} each, give their issue:
finished when every one is merged; left alone when one is still open, or
when there are none; for a person otherwise, when none is open but one was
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
@any callback: succeeds when the code review $1 is still open on the forge.
FUN
__linear__reviews__is_open() {
  [ "$(@get "$1" '.state')" = "$forge__REVIEW_STATE_OPEN" ]
}

: <<'FUN'
@all callback: succeeds when the code review $1 is merged.
FUN
__linear__reviews__is_merged() {
  [ "$(@get "$1" '.state')" = "$forge__REVIEW_STATE_MERGED" ]
}

: <<'PUB_FUN'
Prints the refs of the code reviews $1 that are merged, as a struct array.

Usage: linear__reviews__merged_refs "$reviews"
PUB_FUN
linear__reviews__merged_refs() {
  __linear__reviews__merged_refs__merged="$(@filter "$1" ".state == \"$forge__REVIEW_STATE_MERGED\"")"

  @pluck "$__linear__reviews__merged_refs__merged" '.ref'
}

: <<'PUB_FUN'
Prints the code reviews $1 that are not merged, as a struct array of
{ref, state}.

Usage: linear__reviews__unmerged "$reviews"
PUB_FUN
linear__reviews__unmerged() {
  @filter "$1" ".state != \"$forge__REVIEW_STATE_MERGED\""
}
