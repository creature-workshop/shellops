# A value re-serialized onto one compact line.
{ J_BUF = J_BUF $0 "\n" }
END {
  print json_serialize(json_doc())
}
