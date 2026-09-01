# Prints the jq type name of the value at $SP_PATH; an absent value is null.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __n = json_path_parse(ENVIRON["SP_PATH"])
  if (__n < 0) {
    json_must(json_fail("unsupported path: " ENVIRON["SP_PATH"]))
  }
  __id = json_get(__root, __n)
  print (__id < 0) ? "null" : J_TYPE[__id]
}
