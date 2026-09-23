# lib/git/notes.sh (module)

Git notes as a store keyed by commit: writing one under a ref of its own,
reading it back, listing the commits that carry one, and finding the newest
carrier on a line of history.

## Public functions

### `git__notes__write`

Attaches the contents of <file> to <commit> as its note under <ref>,
replacing the note the commit already carries there. Prints nothing.

  git__notes__write refs/notes/testing-trace 9fa43442 map.json

Usage: git__notes__write <ref> <commit> <file>

### `git__notes__read`

Prints the note <commit> carries under <ref>. Non-zero, printing nothing,
when it carries none or the ref does not exist.

Usage: git__notes__read <ref> <commit>

### `git__notes__commits`

Prints the commits carrying a note under <ref>, one per line, in no
particular order; nothing when the ref does not exist.

Usage: git__notes__commits <ref>

### `git__notes__newest`

Prints the newest commit reachable from <head> that carries a note under
<ref>, newest by history rather than by clock: the first one a walk from the
head meets. Prints nothing when no commit on that history carries one.

  git__notes__newest refs/notes/testing-trace HEAD  ->  9fa43442...

Usage: git__notes__newest <ref> <head>

## Private functions


