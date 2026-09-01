# An array's elements joined with $SP_SEP: strings decoded, null as the
# empty string, other scalars as their lexeme.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __out = ""
  for (__i = 1; __i <= J_N[__root]; __i++) {
    __id = J_CHILD[__root, __i]
    if (__i > 1) {
      __out = __out ENVIRON["SP_SEP"]
    }
    if (J_TYPE[__id] == "string") {
      __out = __out J_STR[__id]
    } else if (J_TYPE[__id] != "null") {
      __out = __out J_RAW[__id]
    }
  }
  print __out
}
