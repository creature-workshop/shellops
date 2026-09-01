# A value as raw text: strings decoded, structured values as compact JSON.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  if (J_TYPE[root] == "string") {
    print J_STR[root]
  } else {
    print json_serialize(root)
  }
}
