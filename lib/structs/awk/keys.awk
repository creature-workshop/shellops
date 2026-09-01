# jq's keys: an object's key names sorted, an array's indices in order.

# The inside of the answer for an array: its indices.
function keys_of_array(root, __out, __i) {
  __out = ""
  for (__i = 1; __i <= J_N[root]; __i++) {
    if (__i > 1) {
      __out = __out ","
    }
    __out = __out (__i - 1)
  }
  return __out
}

# The inside of the answer for an object: its key names, sorted.
function keys_of_object(root, __out, __i, __n, __sorted) {
  __n = json_sorted_keys(root, __sorted)
  __out = ""
  for (__i = 1; __i <= __n; __i++) {
    if (__i > 1) {
      __out = __out ","
    }
    __out = __out json_encode_string(__sorted[__i])
  }
  return __out
}

{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()

  if (J_TYPE[root] == "array") {
    print "[" keys_of_array(root) "]"
  } else if (J_TYPE[root] == "object") {
    print "[" keys_of_object(root) "]"
  } else {
    json_must(json_fail("keys of a " J_TYPE[root]))
  }
}
