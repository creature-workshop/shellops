# Elements of the input array absent from the $SP_B array, input order,
# compared by their serialized form.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()

  J_POS = 1
  b = json_must(json_parse(ENVIRON["SP_B"]))
  for (i = 1; i <= J_N[b]; i++) {
    unwanted[json_serialize(J_CHILD[b, i])] = 1
  }

  out = "["
  sep = ""
  for (i = 1; i <= J_N[root]; i++) {
    element = json_serialize(J_CHILD[root, i])
    if (!(element in unwanted)) {
      out = out sep element
      sep = ","
    }
  }

  print out "]"
}
