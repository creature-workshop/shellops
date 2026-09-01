# The first $SP_END elements of the array -- all of them when it holds
# fewer.

# The count actually taken: $SP_END clamped to the array's length.
function take_count(root, __n) {
  __n = ENVIRON["SP_END"] + 0
  if (__n > J_N[root]) {
    return J_N[root]
  }
  return __n
}

{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  print "[" json_serialize_range(root, 1, take_count(root)) "]"
}
