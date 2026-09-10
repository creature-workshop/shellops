# A string percent-encoded as one URL component, so it can stand as a path
# segment or a parameter value: every byte outside the unreserved set
# becomes %XX, the apostrophe included, which jq 1.6's @uri would leave.
#
#   "'Over cap'!A1:Y"  ->  %27Over%20cap%27%21A1%3AY
@uri | gsub("'"; "%27")
