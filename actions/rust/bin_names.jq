# Splits raw --bins input into a binary-name array on any run of whitespace.
# [[:space:]] runs in Unicode mode here, so it covers space, tab, newline,
# carriage return, form feed, vertical tab and Unicode spaces such as U+00A0 --
# CRLF-authored catalog YAML splits correctly rather than yielding one bogus
# name. Empty pieces are dropped, so leading, trailing and repeated separators
# contribute no name.
# Args: -R -s
[splits("[[:space:]]+") | select(length > 0)]
