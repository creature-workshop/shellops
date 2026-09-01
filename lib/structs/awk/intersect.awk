# Elements of the input array also present in the $SP_B array, input order,
# compared by canonical serialization.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  J_POS = 1
  __b = json_must(json_parse(ENVIRON["SP_B"]))
  for (__i = 1; __i <= J_N[__b]; __i++) {
    __in[json_serialize(J_CHILD[__b, __i])] = 1
  }
  __out = "["
  __sep = ""
  for (__i = 1; __i <= J_N[__root]; __i++) {
    __s = json_serialize(J_CHILD[__root, __i])
    if (__s in __in) {
      __out = __out __sep __s
      __sep = ","
    }
  }
  print __out "]"
}
