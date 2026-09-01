# jq's keys: an object's key names sorted, an array's indices in order.
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  out = "["

  if (J_TYPE[root] == "array") {
    for (i = 1; i <= J_N[root]; i++) {
      if (i > 1) {
        out = out ","
      }
      out = out (i - 1)
    }
  } else if (J_TYPE[root] == "object") {
    n = json_sorted_keys(root, sorted)
    for (i = 1; i <= n; i++) {
      if (i > 1) {
        out = out ","
      }
      out = out json_encode_string(sorted[i])
    }
  } else {
    json_must(json_fail("keys of a " J_TYPE[root]))
  }

  print out "]"
}
