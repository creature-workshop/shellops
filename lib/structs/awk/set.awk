# Sets $SP_N path/value pairs on the document: SP_PATH_i to SP_VAL_i, parsed
# as JSON when SP_ISJSON_i is 1 and taken as a string otherwise. Prints the
# whole document.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  for (__i = 0; __i < ENVIRON["SP_N"] + 0; __i++) {
    if (ENVIRON["SP_ISJSON_" __i] == "1") {
      J_POS = 1
      __val = json_must(json_parse(ENVIRON["SP_VAL_" __i]))
    } else {
      __val = json_string_node(ENVIRON["SP_VAL_" __i])
    }
    __n = json_path_parse(ENVIRON["SP_PATH_" __i])
    if (__n < 0) {
      json_must(json_fail("unsupported path: " ENVIRON["SP_PATH_" __i]))
    }
    if (__n == 0) {
      __root = __val
    } else if (json_set(__root, __n, __val) < 0) {
      json_must(json_fail("cannot set " ENVIRON["SP_PATH_" __i] " on a scalar"))
    }
  }
  print json_serialize(__root)
}
