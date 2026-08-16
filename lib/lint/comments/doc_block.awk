# Shared classification for the comment-structure detectors, loaded between the
# scanner runtime and one detector:
#   awk -f lib/lint/scan.awk -f lib/lint/comments/doc_block.awk -f <detector>.awk
#
# A doc block is the `: <<'DOC' ... DOC` heredoc the shell house style uses for
# module and function documentation. Every other heredoc in a shell source is
# data -- usage text, an embedded program, a fixture -- so telling the two apart
# is the classification every detector here depends on, and it lives in one
# place so they cannot disagree about which bodies are documentation.

# True when LINE opens a doc block rather than a data heredoc. The `:` no-op
# command is what marks it: nothing consumes the body, so its only reader is a
# reader of the source. Heredoc state itself still comes from opens_heredoc.
function is_doc_opener(line) {
  return (line ~ /^:[ \t]*<</)
}

# True when LINE has no non-whitespace content.
function is_blank(line) {
  return (line !~ /[^ \t]/)
}
