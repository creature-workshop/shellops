# An array's first element, null when it has none; anything but an array is
# fatal, as jq's `first` errors.
{ J_BUF = J_BUF $0 "\n" }
END {
  print json_element_or_null(json_doc_array("@first"), 1)
}
