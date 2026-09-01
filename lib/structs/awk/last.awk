# An array's last element, null when it has none; anything but an array is
# fatal, as jq's `last` errors.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc_array("@last")
  print json_element_or_null(root, J_N[root])
}
