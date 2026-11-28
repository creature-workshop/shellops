#!/usr/bin/env bats
# Reading issue references out of prose.
#
# The closing pattern is ported from GitLab's default issue_closing_pattern, so
# these double as a record of which spellings that pattern accepts:
#   https://docs.gitlab.com/administration/issue_closing_pattern/
#
# shellcheck disable=SC2030,SC2031,SC2016

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/linear/refs.sh"
  source "$SHELLOPS_DIR/lib/markdown/api.sh"
}

# Prints the declared-closed IDs for $1 as compact JSON, code already stripped
# the way the action strips it.
closing() {
  json_of "$(linear__extract_closing_ids "$(printf '%s\n' "$1" | markdown__strip_code)" "OPS")"
}

@test "linear__extract_closing_ids: a bare mention declares nothing" {
  run closing "This is unrelated to OPS-319."

  assert_success
  assert_struct "[]"
}

@test "linear__extract_closing_ids: a keyword shown in a backtick span declares nothing" {
  # What this pattern reads is the reason to write about it, and writing about it
  # means quoting it. Three issues were closed by review comments doing exactly
  # this before markdown__strip_code took spans as well as fences.
  run closing "A comment reading \`Closes OPS-1\` is a declaration."

  assert_success
  assert_struct "[]"
}

@test "linear__extract_closing_ids: a declaration beside a quoted one still closes" {
  run closing "Write \`Closes OPS-1\` to declare it. Closes OPS-2."

  assert_success
  assert_struct '["OPS-2"]'
}

@test "linear__extract_closing_ids: every conjugation of every verb family closes" {
  # Four families times four spellings. GitLab accepts all sixteen, and a
  # regression in any one of them is silent -- the issue just stays open.
  for verb in \
    close closes closed closing \
    fix fixes fixed fixing \
    resolve resolves resolved resolving \
    implement implements implemented implementing
  do
    run closing "$verb OPS-1"
    assert_success
    assert_struct "[\"OPS-1\"]"
  done
}

@test "linear__extract_closing_ids: a verb inside a longer word is not a declaration" {
  # Each of these contains a closing verb as a substring: prefixes/fixes,
  # discloses/closes, unfixed/fixed, refixing/fixing. Without a word boundary
  # they all close, and "unfixed OPS-3" closing OPS-3 is the opposite of what
  # the sentence says.
  for prose in \
    "prefixes OPS-1" \
    "discloses OPS-1" \
    "unfixed OPS-1" \
    "refixing OPS-1" \
    "foreclosed OPS-1"
  do
    run closing "$prose"
    assert_success
    assert_struct "[]"
  done
}

@test "linear__extract_closing_ids: an all-caps verb closes" {
  # Deliberately more generous than upstream, whose [Cc]los only accepts two
  # spellings. Nobody typing in caps means something different.
  run closing "CLOSES OPS-4"

  assert_success
  assert_struct '["OPS-4"]'
}

@test "linear__extract_closing_ids: a lowercase reference is normalized" {
  run closing "fixes ops-298"

  assert_success
  assert_struct '["OPS-298"]'
}

@test "linear__extract_closing_ids: a branch name is not a declaration" {
  run closing "Rebased onto fix/ops-312-attach-testmap before merging."

  assert_success
  assert_struct "[]"
}

@test "linear__extract_closing_ids: a chain of references all close" {
  run closing "Closes OPS-1, OPS-2 and OPS-3"

  assert_success
  assert_struct '["OPS-1","OPS-2","OPS-3"]'
}

@test "linear__extract_closing_ids: an Oxford comma does not break the chain" {
  # ", and" is the form upstream's separator allows and an earlier version of
  # ours did not, silently dropping every reference after the comma.
  run closing "Closes OPS-1, and OPS-2"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: whitespace alone chains references" {
  run closing "Closes OPS-1 OPS-2"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: a chain stops at the first non-reference" {
  run closing "Closes OPS-1, then we should look at OPS-99"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_closing_ids: a colon and an issue filler word are tolerated" {
  run closing "Closes: issue OPS-7"

  assert_success
  assert_struct '["OPS-7"]'
}

@test "linear__extract_closing_ids: a markdown-linked reference still closes" {
  run closing "Closes [OPS-1](https://linear.app/example/issue/OPS-1)"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_closing_ids: a chain of linked references closes every one" {
  # An earlier version stepped over the "[" but not the "](url)" after it, so a
  # clause ended at the first link and every reference past it was dropped. The
  # linkifier turns bare chains into exactly this shape, which would have made
  # it change what an author's own sentence meant.
  run closing "Closes [OPS-1](https://x/issue/OPS-1) and [OPS-2](https://x/issue/OPS-2)"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: linked and bare references chain together" {
  run closing "Closes OPS-1, [OPS-2](https://x/issue/OPS-2), and OPS-3"

  assert_success
  assert_struct '["OPS-1","OPS-2","OPS-3"]'
}

@test "linear__extract_closing_ids: a linked reference closes what its text names" {
  # A hand-written link whose halves disagree closes the reference the author
  # wrote, not the one the target happens to spell. The URL is plumbing.
  run closing "Closes [OPS-1](https://x/issue/OPS-99)"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_closing_ids: a reference only in a link target closes nothing" {
  # Prose link text means the verb is not followed by a reference at all, so
  # there is no declaration -- the issue is merely mentioned.
  run closing "Closes [the auth bug](https://x/issue/OPS-42)"

  assert_success
  assert_struct "[]"
}

@test "linear__extract_closing_ids: a bulleted list takes linked references" {
  run closing "Closes:
- [OPS-1](https://x/issue/OPS-1)
- [OPS-2](https://x/issue/OPS-2)"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: a bulleted list closes every item" {
  run closing "Closes:
- OPS-1
- OPS-2"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: every closing verb opens a bulleted list" {
  # The normalizer shares its verb set with the inline matcher, so these come
  # for free -- and a test is what keeps them free.
  for verb in Closes Fixes Resolves Implements; do
    run closing "$verb:
- OPS-1
- OPS-2"
    assert_success
    assert_struct '["OPS-1","OPS-2"]'
  done
}

@test "linear__extract_closing_ids: a bulleted Relates list closes nothing" {
  # "Relates" is not a closing verb, and it is what an author writes precisely
  # when they want the link without the state change.
  run closing "Relates:
- OPS-1
- OPS-2"

  assert_success
  assert_struct "[]"
}

@test "linear__extract_closing_ids: a blank line between opener and list is tolerated" {
  run closing "Closes:

- OPS-1
- OPS-2"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: asterisk and plus bullets work too" {
  run closing "Closes:
* OPS-1
+ OPS-2"

  assert_success
  assert_struct '["OPS-1","OPS-2"]'
}

@test "linear__extract_closing_ids: the first non-bullet line ends the list" {
  run closing "Closes:

- OPS-1

Relates to OPS-99"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_closing_ids: only the leading reference in a bullet closes" {
  run closing "Closes:
- OPS-1 (supersedes OPS-2)"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_closing_ids: prose ending in a colon opens no list" {
  run closing "This changes what the parser closes:
- OPS-77"

  assert_success
  assert_struct "[]"
}

@test "linear__extract_mentioned_ids: reports declared and undeclared alike" {
  run linear__extract_mentioned_ids "Closes OPS-1. Also see OPS-2." "OPS"

  assert_success
  assert_output --partial "OPS-1"
  assert_output --partial "OPS-2"
}

@test "linear__extract_mentioned_ids: sees a reference the list normalizer drops" {
  # Normalization keeps only a bullet's leading token, so the tail would vanish
  # if this read normalized text.
  run linear__extract_mentioned_ids "Closes:
- OPS-1 (supersedes OPS-2)" "OPS"

  assert_success
  assert_output --partial "OPS-2"
}

@test "linear__extract_mentioned_ids: de-duplicates and canonicalizes case" {
  run linear__extract_mentioned_ids "OPS-1 ops-1 OPS-1" "OPS"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_mentioned_ids: a key that continues a word is not an id" {
  # shellops-0.66 is the version in chore/bump-shellops-0.66.0-dev.189, and
  # the slash in fix/ops-1842-x is not a letter or a digit.
  run linear__extract_mentioned_ids \
    "chore/bump-shellops-0.66.0-dev.189 fix/ops-1842-x" "OPS"

  assert_success
  assert_struct '["OPS-1842"]'
}

# linear__extract_refs_only_ids is the one place a bare reference declares a
# closure, which is what makes answering linear/sync-refs with "OPS-1" work.
@test "linear__extract_refs_only_ids: a lone reference declares itself" {
  run linear__extract_refs_only_ids "OPS-320" "OPS"

  assert_success
  assert_struct '["OPS-320"]'
}

@test "linear__extract_refs_only_ids: several references with separators declare all" {
  run linear__extract_refs_only_ids "OPS-1, OPS-2 and OPS-3" "OPS"

  assert_success
  assert_struct '["OPS-1","OPS-2","OPS-3"]'
}

@test "linear__extract_refs_only_ids: surrounding whitespace is not content" {
  run linear__extract_refs_only_ids "
  OPS-1
" "OPS"

  assert_success
  assert_struct '["OPS-1"]'
}

@test "linear__extract_refs_only_ids: a lowercase reference is normalized" {
  run linear__extract_refs_only_ids "ops-7" "OPS"

  assert_success
  assert_struct '["OPS-7"]'
}

@test "linear__extract_refs_only_ids: prose around a reference declares nothing" {
  # The whole point of the rule: a sentence naming an issue is not an answer to
  # "which issues does this close", however short the sentence is.
  for prose in \
    "we should revisit OPS-1 later" \
    "OPS-1 is done" \
    "see OPS-1" \
    "OPS-1?"
  do
    run linear__extract_refs_only_ids "$prose" "OPS"
    assert_success
    assert_struct "[]"
  done
}

@test "linear__extract_refs_only_ids: text with no reference declares nothing" {
  run linear__extract_refs_only_ids "looks good to me" "OPS"

  assert_success
  assert_struct "[]"
}

@test "linear__extract_refs_only_ids: empty text declares nothing" {
  # Guards the degenerate case: with no references, there is no residue either,
  # so a naive check would call an empty comment a declaration.
  run linear__extract_refs_only_ids "" "OPS"

  assert_success
  assert_struct "[]"
}

@test "linear__extract_refs_only_ids: another team's reference is not ours" {
  run linear__extract_refs_only_ids "BLIZZ-1" "OPS"

  assert_success
  assert_struct "[]"
}

OPS_ISSUE_PREFIX="https://linear.app/example/issue"

@test "linear__linkify_refs: a bare identifier becomes a markdown link" {
  run linear__linkify_refs "See OPS-51 for context." "OPS" "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "See [OPS-51](https://linear.app/example/issue/OPS-51) for context."
}

@test "linear__linkify_refs: an already-linked identifier is left alone" {
  run linear__linkify_refs \
    "See [OPS-51](https://linear.app/example/issue/OPS-51) for context." \
    "OPS" \
    "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "See [OPS-51](https://linear.app/example/issue/OPS-51) for context."
}

@test "linear__linkify_refs: an identifier inside a link URL is left alone" {
  run linear__linkify_refs \
    "See [the ticket](https://linear.app/example/issue/OPS-51) please." \
    "OPS" \
    "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "See [the ticket](https://linear.app/example/issue/OPS-51) please."
}

@test "linear__linkify_refs: a fenced block is left alone" {
  run linear__linkify_refs "$(printf '%s\n' 'before' '```' 'OPS-51' '```' 'after')" \
    "OPS" \
    "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "$(printf '%s\n' 'before' '```' 'OPS-51' '```' 'after')"
}

@test "linear__linkify_refs: a backtick span is left alone" {
  run linear__linkify_refs "Write \`OPS-51\` in the body." "OPS" "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "Write \`OPS-51\` in the body."
}

@test "linear__linkify_refs: prose beside a span still wraps" {
  run linear__linkify_refs \
    "Write \`OPS-51\` in the body. Refs OPS-51." \
    "OPS" \
    "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "Write \`OPS-51\` in the body. Refs [OPS-51](https://linear.app/example/issue/OPS-51)."
}

@test "linear__linkify_refs: a second pass is a no-op" {
  first="$(linear__linkify_refs "See OPS-51." "OPS" "$OPS_ISSUE_PREFIX")"
  run linear__linkify_refs "$first" "OPS" "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "$first"
}

@test "linear__linkify_refs: a declaration stays a declaration after wrapping" {
  linked="$(linear__linkify_refs "Closes OPS-51." "OPS" "$OPS_ISSUE_PREFIX")"
  run closing "$linked"

  assert_success
  assert_struct '["OPS-51"]'
}

@test "linear__linkify_refs: another team's identifier is left bare" {
  run linear__linkify_refs "See BLIZZ-1 and OPS-51." "OPS" "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "See BLIZZ-1 and [OPS-51](https://linear.app/example/issue/OPS-51)."
}

@test "linear__issue_url_prefix: drops the identifier and a title slug" {
  run linear__issue_url_prefix \
    "https://linear.app/example/issue/OPS-51/auto-close"

  assert_success
  assert_output "https://linear.app/example/issue"
}

@test "linear__issue_url_prefix: an identifier-only path is enough" {
  run linear__issue_url_prefix "https://linear.app/example/issue/OPS-51"

  assert_success
  assert_output "https://linear.app/example/issue"
}

@test "linear__mentions_in_texts: reads every text it is given" {
  @arr texts "touch OPS-10" "See OPS-51" "feat/ops-99-branch"

  run linear__mentions_in_texts "$texts" "OPS"

  assert_success
  assert_output --partial '"OPS-10"'
  assert_output --partial '"OPS-51"'
  assert_output --partial '"OPS-99"'
}

@test "linear__mentions_in_texts: an identifier named twice is one identifier" {
  @arr texts "Closes OPS-51" "still OPS-51, and ops-51 again"

  run linear__mentions_in_texts "$texts" "OPS"

  assert_success
  assert_struct '["OPS-51"]'
}

@test "linear__mentions_in_texts: an identifier shown as code is an example" {
  @arr texts 'Write `OPS-51` like this. Refs OPS-10.'

  run linear__mentions_in_texts "$texts" "OPS"

  assert_success
  assert_struct '["OPS-10"]'
}

@test "linear__closings_in_texts: reads a declaration out of any of them" {
  @arr texts "feat: a thing" "Closes OPS-51" "see OPS-10"

  run linear__closings_in_texts "$texts" "OPS"

  assert_success
  assert_struct '["OPS-51"]'
}

@test "linear__closings_in_texts: a clause cannot reach into the next text" {
  # Read as one blob, the bare "Closes:" would collect the bullet under it and
  # close an issue whose own author only listed it.
  @arr texts "Rewrote the parser. Closes:" "- OPS-51 is unrelated to this"

  run linear__closings_in_texts "$texts" "OPS"

  assert_success
  assert_struct "[]"
}

@test "linear__closings_in_texts: a bulleted list under its own Closes: still counts" {
  @arr texts "Closes:
- OPS-51
- OPS-84"

  run linear__closings_in_texts "$texts" "OPS"

  assert_success
  assert_struct '["OPS-51","OPS-84"]'
}

@test "linear__closings_in_texts: a keyword shown as code declares nothing" {
  @arr texts 'Write `Closes OPS-51` in the description.'

  run linear__closings_in_texts "$texts" "OPS"

  assert_success
  assert_struct "[]"
}

@test "linear__mentions_in_texts: nothing to read means no mentions" {
  @arr texts "" "no identifiers here"

  run linear__mentions_in_texts "$texts" "OPS"

  assert_success
  assert_struct "[]"
}

# Prints the mention records of $1 read at $2 as compact JSON.
records() {
  json_of "$(linear__mention_records "$1" "$2" "OPS")"
}

@test "linear__mention_records: a clause, a list and a mention, each with its where and how" {
  run records "Closes OPS-1. See OPS-2.

Fixes:
- OPS-3" description

  assert_success
  assert_struct '[{"id":"OPS-1","where":"description","how":"clause"},{"id":"OPS-3","where":"description","how":"list"},{"id":"OPS-2","where":"description","how":"mention"}]'
}

@test "linear__mention_records: an id named twice takes the strongest how" {
  run records "See OPS-1 first, then OPS-1 again. Closes OPS-1." commit

  assert_success
  assert_struct '[{"id":"OPS-1","where":"commit","how":"clause"}]'
}

@test "linear__mention_records: a comment of nothing but identifiers is a reply, prose around one is a mention" {
  run records "OPS-51, OPS-84" comment
  assert_success
  assert_struct '[{"id":"OPS-51","where":"comment","how":"reply"},{"id":"OPS-84","where":"comment","how":"reply"}]'

  run records "we should revisit OPS-51 later" comment
  assert_success
  assert_struct '[{"id":"OPS-51","where":"comment","how":"mention"}]'
}

@test "linear__mention_records: only a comment answers, so a bare id in a thread, a title or a branch is a mention" {
  run records "OPS-412" thread
  assert_struct '[{"id":"OPS-412","where":"thread","how":"mention"}]'

  run records "OPS-10" title
  assert_struct '[{"id":"OPS-10","where":"title","how":"mention"}]'

  run records "feat/ops-99-branch" branch
  assert_struct '[{"id":"OPS-99","where":"branch","how":"mention"}]'
}

@test "linear__mention_records: a keyword in a sentence of a comment is a clause there, and whether it closes is another question" {
  run records "This also closes OPS-84 as a side effect." comment

  assert_success
  assert_struct '[{"id":"OPS-84","where":"comment","how":"clause"}]'
}

@test "linear__mention_records: a comment that is nothing but a closing clause or list is a reply, as one of bare identifiers is, and a quoted clause is not" {
  run records "Closes OPS-84." comment
  assert_success
  assert_struct '[{"id":"OPS-84","where":"comment","how":"reply"}]'

  run records "$(printf 'Closes:\n\n* OPS-84\n* OPS-85')" comment
  assert_success
  assert_struct '[{"id":"OPS-84","where":"comment","how":"reply"},{"id":"OPS-85","where":"comment","how":"reply"}]'

  run records "> Closes OPS-84" comment
  assert_success
  assert_struct '[{"id":"OPS-84","where":"comment","how":"clause"}]'
}

@test "linear__mention_records: code is an example, and no ids is no records" {
  run records 'Write `Closes OPS-51` like this. Refs OPS-10.' description
  assert_struct '[{"id":"OPS-10","where":"description","how":"mention"}]'

  run records "nothing named here" description
  assert_struct '[]'
}

@test "linear__mention_closes: a clause or a list closes in the description or a commit, a reply closes in a comment, and nothing else does" {
  closes() {
    @obj id ".id" "OPS-1" ".where" "$1" ".how" "$2"
    linear__mention_closes "$id"
  }
  assert_equal "$(closes description clause)" true
  assert_equal "$(closes commit list)" true
  assert_equal "$(closes comment reply)" true
  assert_equal "$(closes comment clause)" false
  assert_equal "$(closes thread clause)" false
  assert_equal "$(closes thread reply)" false
  assert_equal "$(closes title mention)" false
  assert_equal "$(closes description mention)" false
}

@test "linear__closing_ids and linear__mentioned_ids: canonical, each once, the closing ones by linear__mention_closes" {
  @obj id ".id" "OPS-84" ".where" "description" ".how" "mention"
  @obj first ".id" "OPS-51" ".where" "description" ".how" "clause"
  @obj second ".id" "OPS-84" ".where" "comment" ".how" "reply"
  @obj third ".id" "OPS-412" ".where" "thread" ".how" "mention"
  @arr records \
    "$id" \
    "$first" \
    "$second" \
    "$third"

  assert_equal "$(json_of "$(linear__closing_ids "$records")")" '["OPS-51","OPS-84"]'
  assert_equal "$(json_of "$(linear__mentioned_ids "$records")")" '["OPS-412","OPS-51","OPS-84"]'
  @arr empty
  assert_equal "$(json_of "$(linear__closing_ids "$empty")")" '[]'
}

# Prints the sources linear__sources_at writes for $1 and the texts $2, as
# compact JSON.
sources_at() {
  json_of "$(linear__sources_at "$1" "$2")"
}

# Prints the records linear__mention_records_in reads from the sources $1
# for the team keys $2, as compact JSON.
mention_records_in() {
  json_of "$(linear__mention_records_in "$1" "$2")"
}

@test "linear__sources_at: one source per text, all written at the same where" {
  @arr value "Closes OPS-1" "see OPS-2"
  run sources_at commit "$value"

  assert_success
  assert_struct '[{"where":"commit","text":"Closes OPS-1"},{"where":"commit","text":"see OPS-2"}]'
}

@test "linear__mention_records_in: reads every source at its own where, in order" {
  @arr value "$(linear__source commit "Closes OPS-1")" "$(linear__source comment "see OPS-2")"
  run mention_records_in "$value" OPS

  assert_success
  assert_struct '[{"id":"OPS-1","where":"commit","how":"clause"},{"id":"OPS-2","where":"comment","how":"mention"}]'
}

@test "linear__keys_pattern: every key as one alternation, and nothing for no keys" {
  @arr names OPS BIZ
  run linear__keys_pattern "$names"

  assert_success
  assert_output "(OPS|BIZ)"

  @arr empty
  run linear__keys_pattern "$empty"

  assert_success
  assert_output ""
}

@test "linear__issue_team_key: the text before the dash" {
  run linear__issue_team_key "KAITOS-12"

  assert_success
  assert_output "KAITOS"
}

@test "linear__extract_mentioned_ids: reads the identifiers of every team in the pattern, and nothing that only looks like one" {
  run linear__extract_mentioned_ids "OPS-1 and BIZ-2, hashed with SHA-256." "(OPS|BIZ)"

  assert_success
  assert_struct '["BIZ-2","OPS-1"]'
}

@test "linear__extract_closing_ids: a clause chains identifiers of different teams" {
  run linear__extract_closing_ids "Closes OPS-1 and BIZ-2" "(OPS|BIZ)"

  assert_success
  assert_struct '["BIZ-2","OPS-1"]'
}

@test "linear__extract_refs_only_ids: identifiers of two teams are still nothing but identifiers" {
  run linear__extract_refs_only_ids "OPS-1, BIZ-2" "(OPS|BIZ)"

  assert_success
  assert_struct '["BIZ-2","OPS-1"]'
}

@test "linear__linkify_refs: links the identifiers of every team in the pattern, and leaves another team's alone" {
  run linear__linkify_refs "See OPS-51 and BIZ-7; KAITOS-3 is not ours." "(OPS|BIZ)" "$OPS_ISSUE_PREFIX"

  assert_success
  assert_output "See [OPS-51](https://linear.app/example/issue/OPS-51) and [BIZ-7](https://linear.app/example/issue/BIZ-7); KAITOS-3 is not ours."
}
