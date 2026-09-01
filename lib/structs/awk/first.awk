# An array's first element, null when it has none.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  print (J_N[__root] >= 1) ? json_serialize(J_CHILD[__root, 1]) : "null"
}
