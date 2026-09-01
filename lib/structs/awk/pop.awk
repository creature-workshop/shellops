# @pop's two lines: the last element (null when there is none), then the
# array without it. Anything but an array is fatal, as jq errors.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc_array("@pop")
  print json_element_or_null(root, J_N[root])
  print "[" json_serialize_range(root, 1, J_N[root] - 1) "]"
}
