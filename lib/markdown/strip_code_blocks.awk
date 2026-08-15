# Drops fenced code blocks, printing everything outside them. The fence lines
# themselves are dropped along with their contents.
#
# An unterminated fence swallows the rest of the input. That is deliberate: a
# document that opens a block and never closes it renders as code to the end in
# every markdown implementation, so treating the tail as prose would disagree
# with what the author sees.

is_code_fence($0) { next }
in_fence          { next }
{ print }
