# Elements of the input array also present in the $SP_B array, input order
# kept. Elements count as the same when their serialized JSON matches.

# The kept elements serialized and comma-joined -- the inside of the
# answer. wanted[] holds the serialized elements of $SP_B.
function intersect_emit(root, wanted, __out, __sep, __i, __element) {
  __out = ""
  __sep = ""
  for (__i = 1; __i <= J_N[root]; __i++) {
    __element = json_serialize(J_CHILD[root, __i])
    if (__element in wanted) {
      __out = __out __sep __element
      __sep = ","
    }
  }
  return __out
}

{ J_BUF = J_BUF $0 "\n" }
END {
  json_element_set(json_env_doc("SP_B"), wanted)
  print "[" intersect_emit(json_doc(), wanted) "]"
}
