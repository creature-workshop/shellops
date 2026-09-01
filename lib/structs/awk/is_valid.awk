# Prints true and exits 0 for one well-formed JSON value; exits 1 otherwise.
{ J_BUF = J_BUF $0 "\n" }
END {
  if (json_parse_doc(json_buf()) < 0) {
    exit 1
  }
  print "true"
}
