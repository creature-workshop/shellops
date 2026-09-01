# Prints the jq type name of the value at $SP_PATH; an absent value is null.
{ J_BUF = J_BUF $0 "\n" }
END {
  node = json_doc_path(json_doc())
  if (node < 0) {
    print "null"
  } else {
    print J_TYPE[node]
  }
}
