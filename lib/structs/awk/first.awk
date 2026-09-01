# An array's first element, null when it has none.
{ J_BUF = J_BUF $0 "\n" }
END {
  print json_element_or_null(json_doc(), 1)
}
