# Appends $SP_N values (SP_VAL_i / SP_ISJSON_i, as in set.awk) to the array
# at $SP_PATH and prints the whole document.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __n = json_path_parse(ENVIRON["SP_PATH"])
  if (__n < 0) {
    json_must(json_fail("unsupported path: " ENVIRON["SP_PATH"]))
  }
  __arr = json_get(__root, __n)
  if (__arr < 0 || J_TYPE[__arr] != "array") {
    json_must(json_fail("no array at " ENVIRON["SP_PATH"]))
  }
  for (__i = 0; __i < ENVIRON["SP_N"] + 0; __i++) {
    if (ENVIRON["SP_ISJSON_" __i] == "1") {
      J_POS = 1
      __val = json_must(json_parse(ENVIRON["SP_VAL_" __i]))
    } else {
      __val = json_string_node(ENVIRON["SP_VAL_" __i])
    }
    J_N[__arr]++
    J_CHILD[__arr, J_N[__arr]] = __val
  }
  print json_serialize(__root)
}
