#!/bin/sh

:<<'MODULE'
Reading Linear issue references out of author-written prose: which issues a
text names, and which it declares closed.

Its own module because nothing here talks to Linear -- the IDs are text until
lib/linear/api.sh is asked to do something with them.
MODULE

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/markdown/api.sh"

: <<'CONST'
Ported from GitLab's default issue_closing_pattern:
https://docs.gitlab.com/administration/issue_closing_pattern/

Lower case only, since matching is case-insensitive. The word boundary that
stops "prefixes" matching as "fixes" is in the pattern below instead, because
an awk program reads this string too and POSIX awk has no \b.
CONST
__linear__refs__CLOSING_VERBS='(clos(e|es|ed|ing)|fix(es|ed|ing)?|resolv(e|es|ed|ing)|implement(s|ed|ing)?)'

:<<'FUN'
Prints the extended regex matching a whole closing clause for a team key: a
verb, an optional colon, an optional "issue"/"issues", then references chained
with commas or "and", each optionally wrapped as a markdown link.

Assembled from named pieces because the finished expression is unreadable.

Usage: __linear__refs__closing_clause_pattern "OPS"
FUN
__linear__refs__closing_clause_pattern() {
  __linear__refs__closing_clause_pattern__ref="$1-[0-9]+"

  # The chain has to step over a link's tail, not just its opening bracket:
  # without that a clause ends at the first "](url)" and later references are
  # lost.
  __linear__refs__closing_clause_pattern__link='\[?'
  __linear__refs__closing_clause_pattern__tail='(\]\([^)]*\))?'

  # Comma, "and", ", and", or bare whitespace, matching upstream's separator.
  __linear__refs__closing_clause_pattern__sep='( *,? +and +| *,? *)'

  __linear__refs__closing_clause_pattern__one="\
${__linear__refs__closing_clause_pattern__link}\
${__linear__refs__closing_clause_pattern__ref}\
${__linear__refs__closing_clause_pattern__tail}"

  __linear__refs__closing_clause_pattern__chain="\
${__linear__refs__closing_clause_pattern__one}\
(${__linear__refs__closing_clause_pattern__sep}\
${__linear__refs__closing_clause_pattern__one})*"

  # \b keeps the verb from matching inside a longer word, so "prefixes OPS-1" is
  # prose. One covers every branch, as the group sits at the match start.
  printf '%s' "\\b${__linear__refs__CLOSING_VERBS}:? +(issues? +)?${__linear__refs__closing_clause_pattern__chain}"
}

:<<'FUN'
Rewrites bulleted closing lists on stdin into the inline form.

Usage: ... | __linear__refs__normalize_closing_lists
FUN
__linear__refs__normalize_closing_lists() {
  awk -v verb="$__linear__refs__CLOSING_VERBS" \
    -f "$SHELLOPS_DIR/lib/linear/normalize_closing_lists.awk"
}

:<<'FUN'
Uppercases and de-duplicates the references on stdin, so "ops-1" and "OPS-1"
are one issue rather than two.

Shared by both extractors because callers subtract one result from the other,
and two spellings of "canonical" would leave a closed issue looking mentioned.

Usage: ... | __linear__refs__canonicalize_ids
FUN
__linear__refs__canonicalize_ids() {
  tr '[:lower:]' '[:upper:]' | sort -u
}

:<<'PUB_FUN'
Prints the issue IDs a text declares closed, as a struct array.

A declaration is a closing keyword followed by the ID: "Closes OPS-1",
"fixes OPS-1, OPS-2 and OPS-3", or a bulleted list beneath a bare "Closes:".
An ID merely mentioned is not returned -- see linear__extract_mentioned_ids.

Expects code to be gone already, via markdown__strip_code: a keyword shown as
an example declares nothing.

Usage: linear__extract_closing_ids "$text" "OPS"
PUB_FUN
linear__extract_closing_ids() {
  __linear__extract_closing_ids__clause="$(__linear__refs__closing_clause_pattern "$2")"

  # Every `|| true` below is because grep exits 1 on no match, which under
  # pipefail reads as a failure rather than as "this text declares nothing".
  #
  # Bullets first, rewritten inline, so everything downstream has one shape.
  __linear__extract_closing_ids__inlined="$(
    printf '%s\n' "$1" | __linear__refs__normalize_closing_lists
  )"

  # Whole clauses, verb and all. Matching the clause before the reference is the
  # entire distinction between "Closes ABC-1" and a bare mention of it.
  __linear__extract_closing_ids__clauses="$(
    printf '%s\n' "$__linear__extract_closing_ids__inlined" \
      | grep -oiE "$__linear__extract_closing_ids__clause" || true
  )"

  # Then the references inside them, in a second pass rather than a capture
  # group, since a chain holds no fixed number of them. Link tails go first so
  # that a URL spelling an ID is not read as a declaration of its own.
  __linear__extract_closing_ids__declared="$(
    printf '%s\n' "$__linear__extract_closing_ids__clauses" \
      | sed -E 's/\]\([^)]*\)//g' \
      | grep -oiE "$2-[0-9]+" \
      | __linear__refs__canonicalize_ids || true
  )"

  @split "$__linear__extract_closing_ids__declared"
}

:<<'PUB_FUN'
Prints every issue ID a text names, declared closed or not, as a struct array.

Reads un-normalized text on purpose: normalization discards a bullet's tail,
and an ID mentioned there is still worth knowing about.

Usage: linear__extract_mentioned_ids "$text" "OPS"
PUB_FUN
linear__extract_mentioned_ids() {
  __linear__extract_mentioned_ids__found="$(
    printf '%s\n' "$1" \
      | grep -oiE "$2-[0-9]+" \
      | __linear__refs__canonicalize_ids || true
  )"

  @split "$__linear__extract_mentioned_ids__found"
}

:<<'PUB_FUN'
Prints every issue ID the given texts name, as one canonical struct array.

TEXTS is a struct array of whatever a reader wrote: a title, a description, a
comment, a branch name. Each is read as prose -- fenced blocks and backtick
spans are dropped first, so an identifier shown as an example is an example --
and an ID named in several of them is one ID.

Usage: linear__mentions_in_texts "$texts" "OPS"
PUB_FUN
linear__mentions_in_texts() {
  __linear__mentions_in_texts__found="$(
    @reduce __linear__refs__add_text_ids \
      "$1" \
      "$(@arr)" \
      "$2" \
      linear__extract_mentioned_ids
  )"

  @unique "$__linear__mentions_in_texts__found"
}

:<<'PUB_FUN'
Prints every issue ID the given texts declare closed, as one canonical struct
array.

Each text is read on its own, which is the point of taking an array rather than
one string: a clause and the references it chains are a single sentence or a
single bulleted list, so a "Closes:" ending one author's text must not collect
the bullets that open the next one's.

Usage: linear__closings_in_texts "$texts" "OPS"
PUB_FUN
linear__closings_in_texts() {
  __linear__closings_in_texts__found="$(
    @reduce __linear__refs__add_text_ids \
      "$1" \
      "$(@arr)" \
      "$2" \
      linear__extract_closing_ids
  )"

  @unique "$__linear__closings_in_texts__found"
}

:<<'FUN'
Adds the IDs EXTRACTOR reads out of one more text to the set so far, the text
stripped of code first: both extractors want prose, and an identifier shown as
an example is an example either way.

Usage: __linear__refs__add_text_ids "$ids" "$text" "OPS" linear__extract_closing_ids
FUN
__linear__refs__add_text_ids() {
  __linear__refs__add_text_ids__text="$(@unwrap "$2")"
  __linear__refs__add_text_ids__prose="$(
    printf '%s\n' "$__linear__refs__add_text_ids__text" | markdown__strip_code
  )"
  __linear__refs__add_text_ids__ids="$(
    "$4" "$__linear__refs__add_text_ids__prose" "$3"
  )"

  @concat "$1" "$__linear__refs__add_text_ids__ids"
}

:<<'FUN'
Prints true when TEXT holds nothing but references to team KEY and the
punctuation joining them, false when it says anything else.

Decided by removal -- take the references and their separators out, then see
whether anything is left -- so the separator grammar is spelled once. The guard
either side of AND keeps it a whole word, leaving "understand" as residue.

Usage: __linear__refs__is_refs_only "$text" "OPS"
FUN
__linear__refs__is_refs_only() {
  __linear__refs__is_refs_only__residue="$(
    printf '%s' "$1" \
      | tr '[:lower:]' '[:upper:]' \
      | sed -E "s/$2-[0-9]+//g" \
      | sed -E 's/(^|[^A-Z])AND([^A-Z]|$)/\1\2/g' \
      | tr -d '[:space:],'
  )"

  # structs-lint: allow -- the word null left in the text is still residue
  @succeeds [ -z "$__linear__refs__is_refs_only__residue" ]
}

:<<'PUB_FUN'
Prints the issue IDs of a text that is nothing but issue IDs, as a struct array.
Any other text yields an empty array. Separators are allowed, so
"OPS-1, OPS-2 and OPS-3" counts.

The one place a bare ID declares a closure, and narrow enough to be safe: a
comment reading only "OPS-1" answers which issues a change closes, while "we
should revisit OPS-1 later" is prose that happens to name one.

Usage: linear__extract_refs_only_ids "$text" "OPS"
PUB_FUN
linear__extract_refs_only_ids() {
  __linear__extract_refs_only_ids__ids="$(linear__extract_mentioned_ids "$1" "$2")"
  if [ "$(@len "$__linear__extract_refs_only_ids__ids")" -eq 0 ]; then
    @split ""
    return 0
  fi

  if [ "$(__linear__refs__is_refs_only "$1" "$2")" != true ]; then
    @split ""
    return 0
  fi

  printf '%s' "$__linear__extract_refs_only_ids__ids"
}

:<<'PUB_FUN'
Prints TEXT with each bare reference to team KEY rewritten as a markdown
link under PREFIX.

A reference that is already a link, or that lives in a fenced block or a
backtick span, is left alone -- so a second pass is a no-op, and an
identifier shown as an example stays an example. Another team's
identifier is not ours.

Usage: linear__linkify_refs "$text" "OPS" "https://linear.app/example/issue"
PUB_FUN
linear__linkify_refs() {
  __linear__linkify_refs__prefix="${3%/}"

  # Feed the text as-is so a trailing newline in the source is not doubled;
  # awk still sees a last line that has none.
  printf '%s' "$1" \
    | awk \
      -v team="$2" \
      -v prefix="$__linear__linkify_refs__prefix" \
      -f "$SHELLOPS_DIR/lib/markdown/lines.awk" \
      -f "$SHELLOPS_DIR/lib/linear/linkify_refs.awk"
}

:<<'PUB_FUN'
Prints the directory an issue URL sits in. PREFIX/OPS-51 is then that
issue; a title slug after the identifier is discarded.

Usage: linear__issue_url_prefix "$url"
PUB_FUN
linear__issue_url_prefix() {
  printf '%s' "$1" | sed -E 's|/[^/]+-[0-9]+(/.*)?$||'
}
