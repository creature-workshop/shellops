# An array's last element, null when it has none.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  print json_element_or_null(root, J_N[root])
}
