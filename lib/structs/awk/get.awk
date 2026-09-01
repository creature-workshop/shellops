# Prints what jq -r prints for the value at $SP_PATH: strings decoded,
# everything else compact JSON, "null" when the path walks off the document.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __n = json_path_parse(ENVIRON["SP_PATH"])
  if (__n < 0) {
    json_must(json_fail("unsupported path: " ENVIRON["SP_PATH"]))
  }
  print json_print_raw(json_get(__root, __n))
}
