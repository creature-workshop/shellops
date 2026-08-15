#!/bin/sh
# Markdown documents for shellops.
#
# A document is a struct string array of lines; the builder verbs append to it
# and markdown_render joins it into a single string. The prose verbs read in the
# other direction, measuring rendered markdown by the text a reader actually
# reads.

import "$SHELLOPS_DIR/lib/structs/api.sh"

:<<'DOC'
Appends a level-1 heading to the document.

Usage: markdown_h1 "$doc" "$header"
DOC
markdown_h1() {
  __markdown_h1__doc="$1"
  __markdown_h1__header="$2"
  @push "$__markdown_h1__doc" "# $__markdown_h1__header"
}

:<<'DOC'
Appends a level-2 heading to the document.

Usage: markdown_h2 "$doc" "$header"
DOC
markdown_h2() {
  __markdown_h2__doc="$1"
  __markdown_h2__header="$2"
  @push "$__markdown_h2__doc" "## $__markdown_h2__header"
}

:<<'DOC'
Appends a level-3 heading to the document.

Usage: markdown_h3 "$doc" "$header"
DOC
markdown_h3() {
  __markdown_h3__doc="$1"
  __markdown_h3__header="$2"
  @push "$__markdown_h3__doc" "### $__markdown_h3__header"
}

:<<'DOC'
Appends a level-4 heading to the document.

Usage: markdown_h4 "$doc" "$header"
DOC
markdown_h4() {
  __markdown_h4__doc="$1"
  __markdown_h4__header="$2"
  @push "$__markdown_h4__doc" "#### $__markdown_h4__header"
}

:<<'DOC'
Indents the last line of the document by two spaces.

Usage: markdown_tab "$doc"
DOC
markdown_tab() {
  __markdown_tab__doc="$1"
  __markdown_tab__peek=".[length-1]"
  @set "$__markdown_tab__doc" "$__markdown_tab__peek" "\"  $(@get "$__markdown_tab__doc" "$__markdown_tab__peek")\""
}

:<<'DOC'
Appends a bullet-list item to the document.

Usage: markdown_bullet "$doc" "$point"
DOC
markdown_bullet() {
  __markdown_bullet__doc="$1"
  __markdown_bullet__point="$2"
  @push "$__markdown_bullet__doc" "- $__markdown_bullet__point"
}

:<<'DOC'
Appends a raw line to the document.

Usage: markdown_line "$doc" "$content"
DOC
markdown_line() {
  __markdown_line__doc="$1"
  __markdown_line__content="$2"
  @push "$__markdown_line__doc" "$__markdown_line__content"
}

:<<'DOC'
Appends a blank line to the document.

Usage: markdown_nl "$doc"
DOC
markdown_nl() {
  @push "$1" ""
}

:<<'DOC'
Opens a fenced code block, optionally tagged with a language.

Usage: markdown_code_start "$doc" "$lang"
DOC
markdown_code_start() {
  __markdown_code_start__doc="$1"
  __markdown_code_start__lang="$2"
  @push "$__markdown_code_start__doc" "\`\`\`$__markdown_code_start__lang"
}

:<<'DOC'
Closes a fenced code block.

Usage: markdown_code_end "$doc"
DOC
markdown_code_end() {
  @push "$1" "\`\`\`"
}

:<<'DOC'
Renders the document into a single newline-joined string.

Usage: markdown_render "$doc"
DOC
markdown_render() {
  # Command substitution strips trailing newlines, so capture a newline with a
  # sentinel and strip it back off to get a literal "\n" separator in POSIX sh.
  __markdown_render__nl="$(printf '\n_')"
  @join "$1" "${__markdown_render__nl%_}"
}

:<<'DOC'
Formats a markdown link. Text defaults to the link target.

Usage: markdown_link "$link" "$text"
DOC
markdown_link() {
  __markdown_link__link="$1"
  __markdown_link__text="${2:-$1}"
  echo "[$__markdown_link__text]($__markdown_link__link)"
}

:<<'DOC'
Reduces markdown to the prose a reader reads, as one whitespace-normalized line.
Quoted text, code, and the markup that carries structure rather than meaning are
dropped, so the result measures what was written rather than how it was
formatted.

Usage: markdown_prose_text "$markdown"
DOC
markdown_prose_text() {
  printf '%s\n' "$1" | awk -f "$SHELLOPS_DIR/lib/markdown/strip_prose.awk"
}

:<<'DOC'
Counts the characters of prose in markdown -- the budget a length limit is
measured against.

Usage: markdown_prose_len "$markdown"
DOC
markdown_prose_len() {
  __markdown_prose_len__text="$(markdown_prose_text "$1")"
  printf '%s' "$__markdown_prose_len__text" | wc -m | tr -d ' '
}
