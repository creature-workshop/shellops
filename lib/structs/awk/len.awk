# jq's length: element count of an array, key count of an object, character
# count of a decoded string, 0 for null.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  if (J_TYPE[__root] == "string") {
    print length(J_STR[__root])
  } else if (J_TYPE[__root] == "null") {
    print 0
  } else if (J_TYPE[__root] == "object" || J_TYPE[__root] == "array") {
    print J_N[__root]
  } else {
    json_must(json_fail("length of a " J_TYPE[__root]))
  }
}
