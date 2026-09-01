# Raw input split on the literal $SP_D into a non-empty string array, after
# trimming the one trailing newline the stream carries.
{ J_BUF = J_BUF $0 "\n" }
END {
  rest = json_buf()
  d = ENVIRON["SP_D"]
  out = "["
  sep = ""

  while (1) {
    at = index(rest, d)
    if (at == 0) {
      piece = rest
    } else {
      piece = substr(rest, 1, at - 1)
      rest = substr(rest, at + length(d))
    }
    if (length(piece) > 0) {
      out = out sep json_encode_string(piece)
      sep = ","
    }
    if (at == 0) {
      break
    }
  }

  print out "]"
}
