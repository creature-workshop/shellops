# An object as its [{key, value}, ...] entries, insertion order kept.

# One {key, value} entry, serialized.
function entry_of(id, i) {
  return "{\"key\":" json_encode_string(J_KEY[id, i]) ",\"value\":" json_serialize(J_CHILD[id, i]) "}"
}

{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  out = ""
  for (i = 1; i <= J_N[root]; i++) {
    if (i > 1) {
      out = out ","
    }
    out = out entry_of(root, i)
  }
  print "[" out "]"
}
