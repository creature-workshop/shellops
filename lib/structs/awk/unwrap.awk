# A value as raw text: strings decoded, structured values as compact JSON.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  print (J_TYPE[__root] == "string") ? J_STR[__root] : json_serialize(__root)
}
