#!/bin/sh
# Markdown documents for shellops.
#
# A document is a struct string array of lines; the builder verbs append to it
# and markdown__render joins it into a single string. The reader verbs go the
# other direction over already-rendered markdown: dropping the parts that are
# someone else's words, and measuring what is left.

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'PUB_FUN'
Appends a level-1 heading to the document.

Usage: markdown__h1 "$doc" "$header"
PUB_FUN
markdown__h1() {
  __markdown__h1__doc="$1"
  __markdown__h1__header="$2"
  @push "$__markdown__h1__doc" "# $__markdown__h1__header"
}

:<<'PUB_FUN'
Appends a level-2 heading to the document.

Usage: markdown__h2 "$doc" "$header"
PUB_FUN
markdown__h2() {
  __markdown__h2__doc="$1"
  __markdown__h2__header="$2"
  @push "$__markdown__h2__doc" "## $__markdown__h2__header"
}

:<<'PUB_FUN'
Appends a level-3 heading to the document.

Usage: markdown__h3 "$doc" "$header"
PUB_FUN
markdown__h3() {
  __markdown__h3__doc="$1"
  __markdown__h3__header="$2"
  @push "$__markdown__h3__doc" "### $__markdown__h3__header"
}

:<<'PUB_FUN'
Appends a level-4 heading to the document.

Usage: markdown__h4 "$doc" "$header"
PUB_FUN
markdown__h4() {
  __markdown__h4__doc="$1"
  __markdown__h4__header="$2"
  @push "$__markdown__h4__doc" "#### $__markdown__h4__header"
}

:<<'PUB_FUN'
Indents the last line of the document by two spaces.

Usage: markdown__tab "$doc"
PUB_FUN
markdown__tab() {
  __markdown__tab__doc="$1"
  __markdown__tab__peek=".[length-1]"
  @set "$__markdown__tab__doc" "$__markdown__tab__peek" "\"  $(@get "$__markdown__tab__doc" "$__markdown__tab__peek")\""
}

:<<'PUB_FUN'
Appends a bullet-list item to the document.

Usage: markdown__bullet "$doc" "$point"
PUB_FUN
markdown__bullet() {
  __markdown__bullet__doc="$1"
  __markdown__bullet__point="$2"
  @push "$__markdown__bullet__doc" "- $__markdown__bullet__point"
}

:<<'PUB_FUN'
Appends a raw line to the document.

Usage: markdown__line "$doc" "$content"
PUB_FUN
markdown__line() {
  __markdown__line__doc="$1"
  __markdown__line__content="$2"
  @push "$__markdown__line__doc" "$__markdown__line__content"
}

:<<'PUB_FUN'
Appends a blank line to the document.

Usage: markdown__nl "$doc"
PUB_FUN
markdown__nl() {
  @push "$1" ""
}

:<<'PUB_FUN'
Opens a fenced code block, optionally tagged with a language.

Usage: markdown__code_start "$doc" "$lang"
PUB_FUN
markdown__code_start() {
  __markdown__code_start__doc="$1"
  __markdown__code_start__lang="$2"
  @push "$__markdown__code_start__doc" "\`\`\`$__markdown__code_start__lang"
}

:<<'PUB_FUN'
Closes a fenced code block.

Usage: markdown__code_end "$doc"
PUB_FUN
markdown__code_end() {
  @push "$1" "\`\`\`"
}

:<<'PUB_FUN'
Renders the document into a single newline-joined string.

Usage: markdown__render "$doc"
PUB_FUN
markdown__render() {
  # Command substitution strips trailing newlines, so capture a newline with a
  # sentinel and strip it back off to get a literal "\n" separator in POSIX sh.
  __markdown__render__nl="$(printf '\n_')"
  @join "$1" "${__markdown__render__nl%_}"
}

:<<'PUB_FUN'
Formats a markdown link. Text defaults to the link target.

Usage: markdown__link "$link" "$text"
PUB_FUN
markdown__link() {
  __markdown__link__link="$1"
  __markdown__link__text="${2:-$1}"
  echo "[$__markdown__link__text]($__markdown__link__link)"
}

:<<'FUN'
Runs the named lib/markdown awk program over stdin, with lines.awk loaded ahead
of it so its shared classifications are in scope.

Repeating -f is how awk spells "load this library": there is no include in the
language, and the one gawk added is an extension mawk rejects. Naming the
program here keeps that spelling in one place instead of at every call site.

Arguments after the program name go to awk as they are, which is how a program
takes a parameter: __markdown__awk paragraph_under_heading -v heading=About.

Usage: ... | __markdown__awk strip_code
FUN
__markdown__awk() {
  __markdown__awk__program="$1"
  shift
  awk \
    -f "$SHELLOPS_DIR/lib/markdown/lines.awk" \
    -f "$SHELLOPS_DIR/lib/markdown/$__markdown__awk__program.awk" \
    "$@"
}

:<<'PUB_FUN'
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
PUB_FUN
markdown__strip_code() {
  __markdown__awk strip_code
}

:<<'PUB_FUN'
Prints true when stdin opens with a blockquote, false otherwise.

Leading blank lines are looked past, so the question is about the first line
with anything on it.

The awk program signals by exit status, as a command must; this is the boundary
where that becomes a value.

Usage: if [ "$(printf '%s\n' "$body" | markdown__has_leading_quote)" = true ]; then
PUB_FUN
markdown__has_leading_quote() {
  @succeeds __markdown__awk has_leading_quote
}

:<<'PUB_FUN'
Drops a leading blockquote from stdin, printing what follows it.

The reader half of the same idea as markdown__strip_code: quoted text is
someone else's words. Here it is specifically the quoted parent of a reply,
which is how a reply is spelled on a forge that has no real reply threads.

Only a leading run of quoted lines is dropped, so a quote the author uses
mid-thought survives. Blank lines above and below that run go with it, and
leading blank lines are dropped whether or not a quote follows them -- pair
this with markdown__has_leading_quote when the distinction matters.

Usage: ... | markdown__strip_leading_quote
PUB_FUN
markdown__strip_leading_quote() {
  __markdown__awk strip_leading_quote
}

:<<'PUB_FUN'
Reduces markdown to the prose a reader reads, as one whitespace-normalized line.
Quoted text, code, and the markup that carries structure rather than meaning are
dropped, so the result measures what was written rather than how it was
formatted.

Usage: markdown__prose_text "$markdown"
PUB_FUN
markdown__prose_text() {
  println "$1" | __markdown__awk strip_prose
}

:<<'PUB_FUN'
Counts the characters of prose in markdown -- the budget a length limit is
measured against.

Usage: markdown__prose_len "$markdown"
PUB_FUN
markdown__prose_len() {
  __markdown__prose_len__text="$(markdown__prose_text "$1")"
  printf '%s' "$__markdown__prose_len__text" | wc -m | tr -d ' '
}

:<<'PUB_FUN'
Prints the inline links in the markdown on stdin, one per line as written,
[text](target), in order; links inside fenced code are left out.

  printf '%s\n' 'See [the form](docs/form.md).' | markdown__links
    ->  [the form](docs/form.md)

Usage: ... | markdown__links
PUB_FUN
markdown__links() {
  __markdown__awk links
}

:<<'PUB_FUN'
Prints the first paragraph under the named heading, from the markdown on stdin,
as one line with its line breaks turned into single spaces. The heading matches
on its text at any level; the paragraph ends at a blank line, the next heading,
or a code fence. Prints an empty line when the heading is absent or nothing but
another heading follows it.

The reader for a document that keeps one paragraph in step with a source
elsewhere -- a profile's About beside a resume's summary -- so the two can be
compared as values.

Usage: markdown__paragraph_under_heading "About" < profile.md
PUB_FUN
markdown__paragraph_under_heading() {
  __markdown__awk paragraph_under_heading -v heading="$1"
}
