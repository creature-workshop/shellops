# An array's elements joined with $SP_SEP: strings decoded, null as the
# empty string, other scalars as their lexeme.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  out = ""

  for (i = 1; i <= J_N[root]; i++) {
    node = J_CHILD[root, i]
    if (i > 1) {
      out = out ENVIRON["SP_SEP"]
    }
    if (J_TYPE[node] == "string") {
      out = out J_STR[node]
    } else if (J_TYPE[node] != "null") {
      out = out J_RAW[node]
    }
  }

  print out
}
