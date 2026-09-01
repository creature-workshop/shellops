# Two arrays in the stream, concatenated: a + b.
{ J_BUF = J_BUF $0 "\n" }
END {
  J_POS = 1
  J_ERR = ""
  __a = json_must(json_parse(json_buf()))
  __b = json_must(json_parse(json_buf()))
  __out = "["
  __sep = ""
  for (__i = 1; __i <= J_N[__a]; __i++) {
    __out = __out __sep json_serialize(J_CHILD[__a, __i])
    __sep = ","
  }
  for (__i = 1; __i <= J_N[__b]; __i++) {
    __out = __out __sep json_serialize(J_CHILD[__b, __i])
    __sep = ","
  }
  print __out "]"
}
