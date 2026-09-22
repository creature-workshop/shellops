#!/usr/bin/env bats
# shellcheck disable=SC2030,SC2031

setup() {
  load helpers/json_setup.bash
  source "$SHELLOPS_DIR/lib/markdown/api.sh"
}

# Feeds its arguments as lines through the stripper. A function rather than
# `bash -c`, which would lose the sourced definition.
stripped() {
  printf '%s\n' "$@" | markdown__strip_code
}

@test "markdown__strip_code: drops a fenced block and its fences" {
  run stripped 'before' '```' 'inside' '```' 'after'

  assert_success
  assert_output "$(printf '%s\n' 'before' 'after')"
}

@test "markdown__strip_code: keeps prose when there is no fence" {
  run stripped 'just' 'prose'

  assert_success
  assert_output "$(printf '%s\n' 'just' 'prose')"
}

@test "markdown__strip_code: a tagged fence is still a fence" {
  run stripped 'before' '```sh' 'echo hi' '```' 'after'

  assert_success
  assert_output "$(printf '%s\n' 'before' 'after')"
}

@test "markdown__strip_code: an indented fence is still a fence" {
  run stripped 'before' '  ```' 'inside' '  ```' 'after'

  assert_success
  assert_output "$(printf '%s\n' 'before' 'after')"
}

@test "markdown__strip_code: two blocks both go" {
  run stripped 'a' '```' 'x' '```' 'b' '```' 'y' '```' 'c'

  assert_success
  assert_output "$(printf '%s\n' 'a' 'b' 'c')"
}

@test "markdown__strip_code: an unterminated fence swallows the rest" {
  # Matches how every markdown renderer treats it, so what we scan agrees with
  # what the author sees.
  run stripped 'before' '```' 'inside' 'still inside'

  assert_success
  assert_output "before"
}

@test "markdown__strip_code: a tilde fence is still a fence" {
  run stripped 'before' '~~~' 'inside' '~~~' 'after'

  assert_success
  assert_output "$(printf '%s\n' 'before' 'after')"
}

@test "markdown__strip_code: a shorter fence inside a longer one is content" {
  # The block holds until its own run is repeated, so a document showing a fence
  # as a sample does not end early on it.
  run stripped 'before' '````' '```' 'inside' '````' 'after'

  assert_success
  assert_output "$(printf '%s\n' 'before' 'after')"
}

@test "markdown__strip_code: an inline span goes, and the prose around it stays" {
  run stripped "the \`Closes OPS-1\` example"

  assert_success
  assert_output "the  example"
}

@test "markdown__strip_code: a span closes on a run of equal length" {
  run stripped "a \`\`code with \` tick\`\` b"

  assert_success
  assert_output "a  b"
}

@test "markdown__strip_code: text after an unmatched backtick stays" {
  run stripped "a \` stray tick b"

  assert_success
  assert_output "a  stray tick b"
}

@test "markdown__strip_code: a declaration outside a span survives one inside it" {
  run stripped "write \`Closes OPS-1\` to declare it. Closes OPS-2."

  assert_success
  assert_output "write  to declare it. Closes OPS-2."
}

quoted() {
  printf '%s\n' "$@" | markdown__has_leading_quote
}

unquoted() {
  printf '%s\n' "$@" | markdown__strip_leading_quote
}

@test "markdown__has_leading_quote: a quotation on the first line" {
  run quoted '> which issues?' '' 'ABC-1'

  assert_success
  assert_output "true"
}

@test "markdown__has_leading_quote: a blank line above the quotation is looked past" {
  run quoted '' '> which issues?' 'ABC-1'

  assert_success
  assert_output "true"
}

@test "markdown__has_leading_quote: prose above the quotation is not a reply" {
  run quoted 'as you said:' '> which issues?'

  assert_success
  assert_output "false"
}

@test "markdown__has_leading_quote: unquoted text is not a reply" {
  run quoted 'ABC-1'

  assert_success
  assert_output "false"
}

@test "markdown__has_leading_quote: empty text is not a reply" {
  run quoted ''

  assert_success
  assert_output "false"
}

@test "markdown__has_leading_quote: a writer with more to say than a pipe holds is not cut off under pipefail" {
  run bash -euo pipefail -c 'source "$SHELLOPS_DIR/.envrc"; import "$SHELLOPS_DIR/lib/markdown/api.sh"; { printf "%s\n" "> which issues?"; seq 1 200000; } | markdown__has_leading_quote'

  assert_success
  assert_output "true"
}

@test "markdown__strip_leading_quote: the quotation and its blank lines go" {
  run unquoted '> which issues?' '' 'ABC-1'

  assert_success
  assert_output "ABC-1"
}

@test "markdown__strip_leading_quote: a multi-line quotation goes whole" {
  run unquoted '> which issues?' '> reply with identifiers' '' 'ABC-1'

  assert_success
  assert_output "ABC-1"
}

@test "markdown__strip_leading_quote: a quotation mid-thought is the author's and stays" {
  run unquoted 'you wrote:' '> which issues?' 'ABC-1'

  assert_success
  assert_output "$(printf '%s\n' 'you wrote:' '> which issues?' 'ABC-1')"
}

@test "markdown__strip_leading_quote: a reply that quotes and says nothing else is empty" {
  run unquoted '> which issues?'

  assert_success
  assert_output ""
}

@test "markdown__strip_leading_quote: unquoted text passes through" {
  run unquoted 'ABC-1' 'and some prose'

  assert_success
  assert_output "$(printf '%s\n' 'ABC-1' 'and some prose')"
}

@test "markdown__link: text defaults to the target" {
  run markdown__link "https://example.test/x"

  assert_success
  assert_output "[https://example.test/x](https://example.test/x)"
}

@test "markdown__link: explicit text wins" {
  run markdown__link "https://example.test/x" "OPS-1"

  assert_success
  assert_output "[OPS-1](https://example.test/x)"
}

# Feeds its arguments as lines through the paragraph reader for the heading
# named first.
paragraph_under() {
  heading="$1"
  shift
  printf '%s\n' "$@" | markdown__paragraph_under_heading "$heading"
}

@test "markdown__paragraph_under_heading: joins the paragraph's lines into one" {
  run paragraph_under 'About' '# Title' '' '## About' 'Two lines' 'of text.' '' '## Next' 'other'

  assert_success
  assert_output "Two lines of text."
}

@test "markdown__paragraph_under_heading: blank lines between heading and paragraph are looked past" {
  run paragraph_under 'About' '## About' '' '' 'Text.'

  assert_success
  assert_output "Text."
}

@test "markdown__paragraph_under_heading: the next heading ends the paragraph" {
  run paragraph_under 'About' '## About' 'Text.' '## Next' 'more'

  assert_success
  assert_output "Text."
}

@test "markdown__paragraph_under_heading: only the first paragraph is printed" {
  run paragraph_under 'About' '## About' 'First.' '' 'Second.'

  assert_success
  assert_output "First."
}

@test "markdown__paragraph_under_heading: a fenced block under the heading is not the paragraph" {
  run paragraph_under 'About' '## About' '```' 'code' '```' 'Text.'

  assert_success
  assert_output "Text."
}

@test "markdown__paragraph_under_heading: a fence after the paragraph starts ends it" {
  run paragraph_under 'About' '## About' 'Text.' '```' 'code' '```' 'more'

  assert_success
  assert_output "Text."
}

@test "markdown__paragraph_under_heading: the heading matches at any level and with closing hashes" {
  run paragraph_under 'About' '### About ###' 'Text.'

  assert_success
  assert_output "Text."
}

@test "markdown__paragraph_under_heading: whitespace inside the lines is squeezed" {
  run paragraph_under 'About' '## About' '  Two   words  ' 'more'

  assert_success
  assert_output "Two words more"
}

@test "markdown__paragraph_under_heading: an absent heading prints an empty line" {
  run paragraph_under 'About' '## Other' 'Text.'

  assert_success
  assert_output ""
}

@test "markdown__paragraph_under_heading: a heading followed only by another heading prints an empty line" {
  run paragraph_under 'About' '## About' '## Next' 'Text.'

  assert_success
  assert_output ""
}
