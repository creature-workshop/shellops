# An object as its [{key, value}, ...] entries, insertion order kept.

# The i-th {key, value} entry, serialized.
function entry_of(id, i) {
  return "{\"key\":" json_encode_string(J_KEY[id, i]) ",\"value\":" json_serialize(J_CHILD[id, i]) "}"
}

# The entries serialized and comma-joined -- the inside of the answer.
function entries_emit(root, __out, __i) {
  __out = ""
  for (__i = 1; __i <= J_N[root]; __i++) {
    if (__i > 1) {
      __out = __out ","
    }
    __out = __out entry_of(root, __i)
  }
  return __out
}

{ J_BUF = J_BUF $0 "\n" }
END {
  print "[" entries_emit(json_doc()) "]"
}
