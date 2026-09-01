# The first $SP_END elements of the array -- all of them when it holds
# fewer.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  n = ENVIRON["SP_END"] + 0
  if (n > J_N[root]) {
    n = J_N[root]
  }
  print "[" json_serialize_range(root, 1, n) "]"
}
