# jq's keys: an object's key names sorted, an array's indices in order.
{ J_BUF = J_BUF $0 "\n" }
END {
  __root = json_must(json_parse_doc(json_buf()))
  __out = "["
  if (J_TYPE[__root] == "array") {
    for (__i = 1; __i <= J_N[__root]; __i++) {
      __out = __out ((__i > 1) ? "," : "") (__i - 1)
    }
  } else if (J_TYPE[__root] == "object") {
    for (__i = 1; __i <= J_N[__root]; __i++) {
      __k[__i] = J_KEY[__root, __i]
    }
    for (__i = 2; __i <= J_N[__root]; __i++) {
      __v = __k[__i]
      for (__j = __i - 1; __j >= 1 && __k[__j] > __v; __j--) {
        __k[__j + 1] = __k[__j]
      }
      __k[__j + 1] = __v
    }
    for (__i = 1; __i <= J_N[__root]; __i++) {
      __out = __out ((__i > 1) ? "," : "") json_encode_string(__k[__i])
    }
  } else {
    json_must(json_fail("keys of a " J_TYPE[__root]))
  }
  print __out "]"
}
