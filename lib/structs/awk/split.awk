# Raw input split on the literal $SP_D into a non-empty string array, after
# trimming the one trailing newline the stream carries.
{ J_BUF = J_BUF $0 "\n" }
END {
  __s = json_buf()
  __d = ENVIRON["SP_D"]
  __out = "["
  __sep = ""
  while (1) {
    __at = index(__s, __d)
    if (__at == 0) {
      __piece = __s
    } else {
      __piece = substr(__s, 1, __at - 1)
      __s = substr(__s, __at + length(__d))
    }
    if (length(__piece) > 0) {
      __out = __out __sep json_encode_string(__piece)
      __sep = ","
    }
    if (__at == 0) {
      break
    }
  }
  print __out "]"
}
