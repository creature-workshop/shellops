# An object's values (or an array's elements) as an array, in order.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __out = "["
  for (__i = 1; __i <= J_N[__root]; __i++) {
    __out = __out ((__i > 1) ? "," : "") json_serialize(J_CHILD[__root, __i])
  }
  print __out "]"
}
