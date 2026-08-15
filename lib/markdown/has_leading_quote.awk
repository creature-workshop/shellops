# Answers whether the text opens with a blockquote, through exit status: 0 when
# the first line with anything on it is quoted, 1 otherwise.
#
# "First line with anything on it" rather than "first line", so that a reply
# whose editor left a blank line above the quotation still reads as one.

is_blank($0) { next }
{ quoted = is_quoted($0); exit }

END { exit !quoted }
