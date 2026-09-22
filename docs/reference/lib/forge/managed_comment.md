# lib/forge/managed_comment.sh (module)

A comment on a code review that an action owns: posted once, rewritten in place
after that, and found again by a marker rather than by remembering an id.

Its own module because nothing here is any one action's: a bot that keeps a
single comment current -- rather than commenting again every pipeline -- wants
the whole set, and the marker discipline is what makes that work.

The marker is the identity, so the lifecycle is closed: whoever can write the
comment can also find it and take it away again, and an action that stops
having something to say is not stuck leaving its last word up forever.

## Public functions

### `forge__is_managed_comment`

Returns 0 when COMMENT is the one MARKER identifies, which is to say the comment
whose first line is MARKER and nothing else.

The whole first line, rather than the marker appearing anywhere: a human writing
about a panel quotes its marker, and matching loosely would adopt that comment
as ours and overwrite what they wrote. Where the marker sits is this module's to
decide, so the test can afford to be exact.

Usage: forge__is_managed_comment "$comment" "<!-- shellops:linear-prompt -->"

### `forge__find_managed_comment`

Prints the comment MARKER identifies among COMMENTS, or nothing when it has
not been posted yet.

The earliest one, if a review somehow carries two -- two pipelines can race to
post the first. That keeps the live comment the one people have been replying
under, and leaves the other inert, rather than consecutive runs taking turns
rewriting a different one. COMMENTS arrives oldest first from every backend, so
the first match is the earliest.

Usage: forge__find_managed_comment "$comments" "$marker"

### `forge__sync_managed_comment`

Writes BODY as the comment MARKER identifies on the code review OPTIONS names,
and prints the id of the comment it wrote: posted when it is not there yet,
rewritten when the text has changed. Prints nothing when the
text matches what is already there, so a rerun over an unchanged review is not
an edit -- which is what keeps a long-lived review from collecting a
notification per pipeline.

MARKER is prepended here, and BODY is passed without it: the comment is
findable next run because this wrote the marker, not because a caller
remembered to.

Usage: forge__sync_managed_comment "$options" "$comments" "$marker" "$body"

### `forge__delete_managed_comment`

Takes the comment MARKER identifies off the code review OPTIONS names, and
prints the id it removed. Prints nothing when there is none of ours there, so
retracting a comment twice is not an error -- the state asked for is the state
reached either way.

Usage: forge__delete_managed_comment "$options" "$comments" "$marker"

## Private functions


