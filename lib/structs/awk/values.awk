# An object's values (or an array's elements) as an array, in order.
{ J_BUF = J_BUF $0 "\n" }
END {
  print "[" json_serialize_children(json_doc()) "]"
}
