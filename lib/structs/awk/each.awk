# One element (or object value) per line, compact -- what the shell HOFs read.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  for (i = 1; i <= J_N[root]; i++) {
    print json_serialize(J_CHILD[root, i])
  }
}
