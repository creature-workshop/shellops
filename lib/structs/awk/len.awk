# jq's length: element count of an array, key count of an object, character
# count of a decoded string, 0 for null.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  kind = J_TYPE[root]

  if (kind == "string") {
    print length(J_STR[root])
  } else if (kind == "null") {
    print 0
  } else if (kind == "object" || kind == "array") {
    print J_N[root]
  } else {
    json_must(json_fail("length of a " kind))
  }
}
