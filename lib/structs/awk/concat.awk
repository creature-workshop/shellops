# Two arrays in the stream, concatenated: a + b.
{ J_BUF = J_BUF $0 "\n" }
END {
  J_POS = 1
  J_ERR = ""
  a = json_must(json_parse(json_buf()))
  b = json_must(json_parse(json_buf()))

  left = json_serialize_children(a)
  right = json_serialize_children(b)
  comma = (left != "" && right != "") ? "," : ""

  print "[" left comma right "]"
}
