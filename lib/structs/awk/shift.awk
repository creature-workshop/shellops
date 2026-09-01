# @shift's two lines: the first element (null when there is none), then the
# array without it. Anything but an array is fatal, as jq errors.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc_array("@shift")
  print json_element_or_null(root, 1)
  print "[" json_serialize_range(root, 2, J_N[root]) "]"
}
