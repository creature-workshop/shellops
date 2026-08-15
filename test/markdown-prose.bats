#!/usr/bin/env bats

setup() {
  load helpers/setup.bash
}

# ==========================================================================
# markdown_prose_text -- what counts as prose
# ==========================================================================

@test "markdown_prose_text: passes plain prose through unchanged" {
  run markdown_prose_text "Fix the null deref when the file is empty."
  assert_success
  assert_output "Fix the null deref when the file is empty."
}

@test "markdown_prose_text: collapses whitespace and joins lines" {
  run markdown_prose_text "one   two
three"
  assert_output "one two three"
}

@test "markdown_prose_text: drops fenced code blocks" {
  run markdown_prose_text "before
\`\`\`bash
echo hidden
\`\`\`
after"
  assert_output "before after"
}

@test "markdown_prose_text: drops tilde-fenced code blocks" {
  run markdown_prose_text "before
~~~
echo hidden
~~~
after"
  assert_output "before after"
}

@test "markdown_prose_text: treats a mismatched fence inside a block as content" {
  run markdown_prose_text "before
~~~
\`\`\`
echo hidden
~~~
after"
  assert_output "before after"
}

@test "markdown_prose_text: drops inline code spans" {
  run markdown_prose_text "the \`parse_config\` helper"
  assert_output "the helper"
}

@test "markdown_prose_text: closes a multi-backtick span on an equal run" {
  run markdown_prose_text "a \`\`code with \` tick\`\` b"
  assert_output "a b"
}

@test "markdown_prose_text: keeps text after an unmatched backtick" {
  run markdown_prose_text "a \` stray tick b"
  assert_output "a stray tick b"
}

@test "markdown_prose_text: drops blockquoted text" {
  run markdown_prose_text "> they said this
> and this
my reply"
  assert_output "my reply"
}

@test "markdown_prose_text: drops single-line HTML comments" {
  run markdown_prose_text "before <!-- hidden --> after"
  assert_output "before after"
}

@test "markdown_prose_text: drops HTML comments spanning lines" {
  run markdown_prose_text "before
<!-- hidden
still hidden -->
after"
  assert_output "before after"
}

@test "markdown_prose_text: keeps link text and drops the URL" {
  run markdown_prose_text "see [the issue](https://example.com/a/very/long/path) now"
  assert_output "see the issue now"
}

@test "markdown_prose_text: keeps reference link text" {
  run markdown_prose_text "see [the issue][ref] now"
  assert_output "see the issue now"
}

@test "markdown_prose_text: drops link definition lines" {
  run markdown_prose_text "text
[ref]: https://example.com/target"
  assert_output "text"
}

@test "markdown_prose_text: drops images entirely" {
  run markdown_prose_text "before ![a screenshot](https://example.com/i.png) after"
  assert_output "before after"
}

@test "markdown_prose_text: drops bare URLs and autolinks" {
  run markdown_prose_text "see https://example.com/x and <https://example.com/y> here"
  assert_output "see and here"
}

@test "markdown_prose_text: strips HTML tags but keeps their text" {
  run markdown_prose_text "<details><summary>Detail</summary>
Inner text counts.
</details>"
  assert_output "Detail Inner text counts."
}

@test "markdown_prose_text: strips heading hashes" {
  run markdown_prose_text "## Summary"
  assert_output "Summary"
}

@test "markdown_prose_text: strips list bullets and task checkboxes" {
  run markdown_prose_text "- [ ] run the tests
- [x] update the docs
1. then this"
  assert_output "run the tests update the docs then this"
}

@test "markdown_prose_text: keeps table cells and drops the alignment row" {
  run markdown_prose_text "| col | other |
|-----|-------|
| a   | b     |"
  assert_output "col other a b"
}

@test "markdown_prose_text: drops horizontal rules" {
  run markdown_prose_text "before
---
after"
  assert_output "before after"
}

@test "markdown_prose_text: drops the content of an HTML pre container" {
  run markdown_prose_text "before
<pre>
a line of code that would otherwise cost a lot
</pre>
after"
  assert_output "before after"
}

@test "markdown_prose_text: drops inline HTML code containers" {
  run markdown_prose_text "call <code>some_function()</code> first"
  assert_output "call first"
}

@test "markdown_prose_text: drops an HTML code container carrying attributes" {
  run markdown_prose_text "call <code class=\"sh\">some_function()</code> first"
  assert_output "call first"
}

@test "markdown_prose_text: drops a code container nested in a pre container" {
  run markdown_prose_text "before <pre><code>hidden</code></pre> after"
  assert_output "before after"
}

@test "markdown_prose_text: holds the pre container to its own tag name" {
  run markdown_prose_text "my <precious>ring</precious> stays"
  assert_output "my ring stays"
}

@test "markdown_prose_text: an unclosed pre container swallows what follows" {
  run markdown_prose_text "head
<pre>
swallowed"
  assert_output "head"
}

@test "markdown_prose_text: a pre container shown inside a fence stays an example" {
  run markdown_prose_text "intro
\`\`\`html
<pre>sample</pre>
\`\`\`
tail"
  assert_output "intro tail"
}

@test "markdown_prose_text: a pre container named in a backtick span stays an example" {
  run markdown_prose_text "a \`<pre>\` mention then more prose survives"
  assert_output "a mention then more prose survives"
}

@test "markdown_prose_text: drops img tags and their alt text" {
  run markdown_prose_text "before <img src=\"a.png\" alt=\"a wordy description\"/> after"
  assert_output "before after"
}

@test "markdown_prose_text: decodes entities to the character they render as" {
  run markdown_prose_text "a&nbsp;b &amp; use &lt;div&gt; and &quot;quotes&quot;"
  assert_output "a b & use <div> and \"quotes\""
}

@test "markdown_prose_text: decodes an escaped entity only once" {
  run markdown_prose_text "literal &amp;lt; text"
  assert_output "literal &lt; text"
}

@test "markdown_prose_text: yields nothing for input that is entirely code" {
  run markdown_prose_text "\`\`\`
echo hidden
\`\`\`"
  assert_output ""
}

# ==========================================================================
# markdown_prose_len
# ==========================================================================

@test "markdown_prose_len: counts the characters a reader reads" {
  run markdown_prose_len "hello world"
  assert_output "11"
}

@test "markdown_prose_len: excludes code, quotes, and URLs from the count" {
  run markdown_prose_len "hello world
> a quoted line that would otherwise cost a lot of characters
\`\`\`
a fenced block that would otherwise cost a lot of characters
\`\`\`
[link](https://example.com/a/long/url/that/does/not/count)"
  assert_output "16"
}

@test "markdown_prose_len: is zero for empty input" {
  run markdown_prose_len ""
  assert_output "0"
}

@test "markdown_prose_len: is zero for input that is entirely markup" {
  run markdown_prose_len "<!-- just a comment -->"
  assert_output "0"
}

@test "markdown_prose_len: charges the same for code however it is wrapped" {
  local fenced tagged
  fenced="$(markdown_prose_len "the remark
\`\`\`
a line of code
\`\`\`")"
  tagged="$(markdown_prose_len "the remark
<pre>a line of code</pre>")"
  [ "$fenced" = "$tagged" ]
  [ "$fenced" = "10" ]
}

@test "markdown_prose_len: charges an entity for the character it renders as" {
  run markdown_prose_len "a&nbsp;b"
  assert_output "3"
}
