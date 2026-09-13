# A run of values, each preceded by RS (U+001E), as an array: a value that
# parses whole as JSON joins as that value, any other joins as a string.
# The text before the first RS is the empty lead-in and is skipped, so an
# empty run is [].
{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_new("array")
  n = split(json_buf(), part, "\036")
  for (i = 2; i <= n; i++) {
    json_array_append(root, json_value_or_string(part[i]))
  }
  print json_serialize(root)
}
