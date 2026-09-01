# One element (or object value) per line, compact -- what the shell HOFs read.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  for (__i = 1; __i <= J_N[__root]; __i++) {
    print json_serialize(J_CHILD[__root, __i])
  }
}
