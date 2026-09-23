# lib/linear/refs.sh (module)

Reading Linear issue references out of author-written prose: which issues a
text names, and which it declares closed.

Its own module because nothing here talks to Linear -- the IDs are text until
lib/linear/api.sh is asked to do something with them.

## Public functions

### `linear__extract_closing_ids`

Prints the issue IDs a text declares closed, as a struct array.

A declaration is a closing keyword followed by the ID: "Closes OPS-1",
"fixes OPS-1, OPS-2 and OPS-3", or a bulleted list beneath a bare "Closes:".
An ID merely mentioned is not returned -- see linear__extract_mentioned_ids.

Expects code to be gone already, via markdown__strip_code: a keyword shown as
an example declares nothing.

Usage: linear__extract_closing_ids "$text" "OPS"

### `linear__extract_mentioned_ids`

Prints every issue ID a text names, declared closed or not, as a struct array.

Reads un-normalized text on purpose: normalization discards a bullet's tail,
and an ID mentioned there is still worth knowing about.

Usage: linear__extract_mentioned_ids "$text" "OPS"

### `linear__mentions_in_texts`

Prints every issue ID the given texts name, as one canonical struct array.

TEXTS is a struct array of whatever a reader wrote: a title, a description, a
comment, a branch name. Each is read as prose -- fenced blocks and backtick
spans are dropped first, so an identifier shown as an example is an example --
and an ID named in several of them is one ID.

Usage: linear__mentions_in_texts "$texts" "OPS"

### `linear__closings_in_texts`

Prints every issue ID the given texts declare closed, as one canonical struct
array.

Each text is read on its own, which is the point of taking an array rather than
one string: a clause and the references it chains are a single sentence or a
single bulleted list, so a "Closes:" ending one author's text must not collect
the bullets that open the next one's.

Usage: linear__closings_in_texts "$texts" "OPS"

### `linear__extract_refs_only_ids`

Prints the issue IDs of a text that is nothing but issue IDs, as a struct array.
Any other text yields an empty array. Separators are allowed, so
"OPS-1, OPS-2 and OPS-3" counts.

The one place a bare ID declares a closure, and narrow enough to be safe: a
comment reading only "OPS-1" answers which issues a change closes, while "we
should revisit OPS-1 later" is prose that happens to name one.

Usage: linear__extract_refs_only_ids "$text" "OPS"

### `linear__linkify_refs`

Prints TEXT with each bare reference to team KEY rewritten as a markdown
link under PREFIX.

A reference that is already a link, or that lives in a fenced block or a
backtick span, is left alone -- so a second pass is a no-op, and an
identifier shown as an example stays an example. Another team's
identifier is not ours.

Usage: linear__linkify_refs "$text" "OPS" "https://linear.app/example/issue"

### `linear__issue_url_prefix`

Prints the directory an issue URL sits in. PREFIX/OPS-51 is then that
issue; a title slug after the identifier is discarded.

Usage: linear__issue_url_prefix "$url"

## Private functions

- `__linear__refs__closing_clause_pattern`
- `__linear__refs__normalize_closing_lists`
- `__linear__refs__canonicalize_ids`
- `__linear__refs__add_text_ids`
- `__linear__refs__is_refs_only`

## Constants and variables

### `__linear__refs__CLOSING_VERBS` (private constant)

Ported from GitLab's default issue_closing_pattern:
https://docs.gitlab.com/administration/issue_closing_pattern/

Lower case only, since matching is case-insensitive. The word boundary that
stops "prefixes" matching as "fixes" is in the pattern below instead, because
an awk program reads this string too and POSIX awk has no \b.

