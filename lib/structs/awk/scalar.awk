# The structs scalar coercion of the value at $SP_PATH: an array yields its
# first element, null and absence the empty string, strings themselves, and
# anything else its JSON text.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __n = json_path_parse(ENVIRON["SP_PATH"])
  if (__n < 0) {
    json_must(json_fail("unsupported path: " ENVIRON["SP_PATH"]))
  }
  __id = json_get(__root, __n)
  if (__id >= 0 && J_TYPE[__id] == "array") {
    __id = (J_N[__id] >= 1) ? J_CHILD[__id, 1] : -1
  }
  if (__id < 0 || J_TYPE[__id] == "null") {
    print ""
  } else if (J_TYPE[__id] == "string") {
    print J_STR[__id]
  } else {
    print json_serialize(__id)
  }
}
