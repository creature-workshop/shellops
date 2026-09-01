# The structs scalar coercion of the value at $SP_PATH: an array yields its
# first element, null and absence the empty string, strings themselves, and
# anything else its JSON text.
{ J_BUF = J_BUF $0 "\n" }
END {
  node = json_doc_path(json_doc())

  if (node >= 0 && J_TYPE[node] == "array") {
    if (J_N[node] >= 1) {
      node = J_CHILD[node, 1]
    } else {
      node = -1
    }
  }

  if (node < 0 || J_TYPE[node] == "null") {
    print ""
  } else if (J_TYPE[node] == "string") {
    print J_STR[node]
  } else {
    print json_serialize(node)
  }
}
