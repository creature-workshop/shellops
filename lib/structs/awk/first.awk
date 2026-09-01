# An array's first element, null when it has none.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  if (J_N[root] >= 1) {
    print json_serialize(J_CHILD[root, 1])
  } else {
    print "null"
  }
}
