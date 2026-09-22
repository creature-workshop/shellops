# lib/releases/notes.sh (module)

The release notes for a span of history: every code review a commit in the
span names, read off the forge, grouped as releases.json says, rendered as
markdown. A tag's forge release carries them (cli/publish-release), and so
does the merge request that promotes a version (cli/promote), so a reviewer
reads what ships before it does.

## Public functions

### `releases__release_notes_between`

Prints the release notes for the commits after <from> up to <to>, dated
today, or "No changes." when no commit lies between them. <token> reads the
code reviews off the forge.

  releases__release_notes_between 0.65.0 origin/main "$token"
    ->  Released on September 16th, 2026 ...
        ## Impact
        - ...

Usage: releases__release_notes_between <from> <to> <token>

### `releases__release_notes_date`

Prints the day and time the notes are dated, in the reader's words.

  releases__release_notes_date  ->  September 16th, 2026 11:02 PM MDT

## Private functions


