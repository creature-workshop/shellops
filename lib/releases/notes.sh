#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/markdown/api.sh" \
  "$SHELLOPS_DIR/lib/releases/api.sh" \
  "$SHELLOPS_DIR/lib/time/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'MODULE'
The release notes for a span of history: every code review a commit in the
span names, read off the forge, grouped as releases.json says, rendered as
markdown. A tag's forge release carries them (cli/publish-release), and so
does the merge request that promotes a version (cli/promote), so a reviewer
reads what ships before it does.
MODULE

: <<'PUB_FUN'
Prints the release notes for the commits after <from> up to <to>, dated
today, or "No changes." when no commit lies between them. <token> reads the
code reviews off the forge.

  releases__release_notes_between 0.65.0 origin/main "$token"
    ->  Released on September 16th, 2026 ...
        ## Impact
        - ...

Usage: releases__release_notes_between <from> <to> <token>
PUB_FUN
releases__release_notes_between() {
  __releases__release_notes_between__commits="$(versions__list_commits "$1" "$2")"
  if [ "$(@len "$__releases__release_notes_between__commits")" -eq 0 ]; then
    printf 'No changes.\n'
    return 0
  fi

  __releases__release_notes_between__reviews="$(releases__fetch_review_metadata "$__releases__release_notes_between__commits" "$3")"
  __releases__release_notes_between__grouped="$(releases__group_prs "$__releases__release_notes_between__reviews")"
  __releases__release_notes_between__doc="$(releases__build_release_doc "$__releases__release_notes_between__grouped" "$(releases__release_notes_date)")"
  markdown__render "$__releases__release_notes_between__doc"
}

: <<'PUB_FUN'
Prints the day and time the notes are dated, in the reader's words.

  releases__release_notes_date  ->  September 16th, 2026 11:02 PM MDT
PUB_FUN
releases__release_notes_date() {
  __releases__release_notes_date__date="$(time__get_date)"

  @let "$__releases__release_notes_date__date" __releases__release_notes_date__ year month day day_suffix hours_12 minutes ampm timezone
  printf '%s %s%s, %s %s:%s %s %s\n' \
    "$__releases__release_notes_date__month" \
    "$__releases__release_notes_date__day" \
    "$__releases__release_notes_date__day_suffix" \
    "$__releases__release_notes_date__year" \
    "$__releases__release_notes_date__hours_12" \
    "$__releases__release_notes_date__minutes" \
    "$__releases__release_notes_date__ampm" \
    "$__releases__release_notes_date__timezone"
  @unlet __releases__release_notes_date__ year month day day_suffix hours_12 minutes ampm timezone
}
