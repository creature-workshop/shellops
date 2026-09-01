# Numeric elements summed. Null elements pass (jq's + treats null as
# identity) and an empty array is 0; any other element type is fatal.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  total = 0
  for (i = 1; i <= J_N[root]; i++) {
    kind = J_TYPE[J_CHILD[root, i]]
    if (kind == "number") {
      total += J_RAW[J_CHILD[root, i]] + 0
    } else if (kind != "null") {
      json_must(json_fail("sum of a " kind))
    }
  }
  print total
}
