# emit.awk -- writing the lines of an OPX document, shared by every awk
# program that writes OPX so no two of them spell a node differently.
#
# Ids are handed out in order, five characters from the 64 the format
# allows, so the same tree always prints the same bytes:
#
#   opx_emit_composite(1, "suite")          ->  aaaab 1.suite
#   opx_emit_leaf(2, "name", "string", "a") ->  aaaac 2.name:string."a"

# The next unused node id.
function opx_next_id(__alphabet, __n, __id, __i) {
  __alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
  __n = OPX_IDS++
  __id = ""
  for (__i = 1; __i <= 5; __i++) {
    __id = substr(__alphabet, (__n % 64) + 1, 1) __id
    __n = int(__n / 64)
  }
  return __id
}

# One character of a string value as OPX writes it.
function opx_escape_char(c) {
  if (c == "\"") {
    return "\\\""
  }
  if (c == "\\") {
    return "\\\\"
  }
  if (c == "\n") {
    return "\\n"
  }
  if (c == "\t") {
    return "\\t"
  }
  if (c == "\r") {
    return "\\r"
  }
  return c
}

# Text as a quoted, escaped string value.
function opx_quote(s, __out, __i) {
  __out = ""
  for (__i = 1; __i <= length(s); __i++) {
    __out = __out opx_escape_char(substr(s, __i, 1))
  }
  return "\"" __out "\""
}

# Prints a composite node.
function opx_emit_composite(depth, role) {
  printf "%s %d.%s\n", opx_next_id(), depth, role
}

# Prints a leaf node. A string's value is quoted here; any other type's is
# printed as given.
function opx_emit_leaf(depth, role, type, value) {
  if (type == "string") {
    value = opx_quote(value)
  }
  printf "%s %d.%s:%s.%s\n", opx_next_id(), depth, role, type, value
}
