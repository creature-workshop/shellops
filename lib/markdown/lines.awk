# The line classifications the lib/markdown programs share.
#
# They have to agree: markdown_has_leading_quote decides whether a comment is a
# reply and markdown_strip_leading_quote then removes the quotation it found, so
# two spellings of "quoted line" would let the first say yes while the second
# removed nothing -- which downstream is indistinguishable from a comment that
# never had a quotation.

function is_blank(line) {
  return line ~ /^[[:space:]]*$/
}

function is_quoted(line) {
  return line ~ /^[[:space:]]*>/
}

# A fence is a line whose first non-space characters are three backticks, which
# covers both a bare ``` and a tagged ```sh.
function is_fence(line) {
  return line ~ /^[[:space:]]*```/
}
