# A string percent-encoded as one URL component: every byte outside RFC
# 3986's unreserved set becomes %XX. jq 1.6's @uri leaves the sub-delims
# ! * ' ( ) as they are and jq 1.7's encodes them, so the five are encoded
# here and a URL reads the same under either.
#
#   "'Over cap'!A1:Y"  ->  "%27Over%20cap%27%21A1%3AY"
def uri_component:
  @uri
  | gsub("!"; "%21")
  | gsub("[*]"; "%2A")
  | gsub("'"; "%27")
  | gsub("[(]"; "%28")
  | gsub("[)]"; "%29");
