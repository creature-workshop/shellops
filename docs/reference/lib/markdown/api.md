# lib/markdown/api.sh

*Undocumented.*

## Public functions

### `markdown__h1`

Appends a level-1 heading to the document.

Usage: markdown__h1 "$doc" "$header"

### `markdown__h2`

Appends a level-2 heading to the document.

Usage: markdown__h2 "$doc" "$header"

### `markdown__h3`

Appends a level-3 heading to the document.

Usage: markdown__h3 "$doc" "$header"

### `markdown__h4`

Appends a level-4 heading to the document.

Usage: markdown__h4 "$doc" "$header"

### `markdown__tab`

Indents the last line of the document by two spaces.

Usage: markdown__tab "$doc"

### `markdown__bullet`

Appends a bullet-list item to the document.

Usage: markdown__bullet "$doc" "$point"

### `markdown__line`

Appends a raw line to the document.

Usage: markdown__line "$doc" "$content"

### `markdown__nl`

Appends a blank line to the document.

Usage: markdown__nl "$doc"

### `markdown__code_start`

Opens a fenced code block, optionally tagged with a language.

Usage: markdown__code_start "$doc" "$lang"

### `markdown__code_end`

Closes a fenced code block.

Usage: markdown__code_end "$doc"

### `markdown__render`

Renders the document into a single newline-joined string.

Usage: markdown__render "$doc"

### `markdown__link`

Formats a markdown link. Text defaults to the link target.

Usage: markdown__link "$link" "$text"

### `markdown__strip_code`

Drops code from stdin -- fenced blocks and inline backtick spans alike --
printing the prose around it.

For readers of markdown the rest of this module builds: code is quoted material,
a pasted log or a sample of syntax, so anything scanning a document for
statements its author is making should not see inside it. An MR whose
description quotes a log line reading "Closed OPS-299" is otherwise
indistinguishable from one declaring that closure.

Spans count for the same reason, and learning that cost three issues: review
comments explaining this matcher wrote `Closes OPS-1` as an example, and the
merge closed OPS-1. A span is how anyone writes syntax they are talking about
rather than using.

Usage: ... | markdown__strip_code

### `markdown__has_leading_quote`

Prints true when stdin opens with a blockquote, false otherwise.

Leading blank lines are looked past, so the question is about the first line
with anything on it.

The awk program signals by exit status, as a command must; this is the boundary
where that becomes a value.

Usage: if [ "$(printf '%s\n' "$body" | markdown__has_leading_quote)" = true ]; then

### `markdown__strip_leading_quote`

Drops a leading blockquote from stdin, printing what follows it.

The reader half of the same idea as markdown__strip_code: quoted text is
someone else's words. Here it is specifically the quoted parent of a reply,
which is how a reply is spelled on a forge that has no real reply threads.

Only a leading run of quoted lines is dropped, so a quote the author uses
mid-thought survives. Blank lines above and below that run go with it, and
leading blank lines are dropped whether or not a quote follows them -- pair
this with markdown__has_leading_quote when the distinction matters.

Usage: ... | markdown__strip_leading_quote

### `markdown__prose_text`

Reduces markdown to the prose a reader reads, as one whitespace-normalized line.
Quoted text, code, and the markup that carries structure rather than meaning are
dropped, so the result measures what was written rather than how it was
formatted.

Usage: markdown__prose_text "$markdown"

### `markdown__prose_len`

Counts the characters of prose in markdown -- the budget a length limit is
measured against.

Usage: markdown__prose_len "$markdown"

### `markdown__paragraph_under_heading`

Prints the first paragraph under the named heading, from the markdown on stdin,
as one line with its line breaks turned into single spaces. The heading matches
on its text at any level; the paragraph ends at a blank line, the next heading,
or a code fence. Prints an empty line when the heading is absent or nothing but
another heading follows it.

The reader for a document that keeps one paragraph in step with a source
elsewhere -- a profile's About beside a resume's summary -- so the two can be
compared as values.

Usage: markdown__paragraph_under_heading "About" < profile.md

## Private functions

- `__markdown__awk`

