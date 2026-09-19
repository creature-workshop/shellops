# emit.awk -- writing the lines of an OPX document, shared by every awk
# program that writes OPX so no two of them spell a node differently.
#
# An id is five characters drawn at random from the 64 the format allows and
# never handed out twice by one program. The caller seeds the draw with
# -v seed=<number>, so two programs of one compilation do not repeat each
# other's ids; with no seed the draw is seeded from the clock.
#
#   opx_emit_composite(1, "suite")          ->  xK_mQ 1.suite
#   opx_emit_leaf(2, "name", "string", "a") ->  Lp3qR 2.name:string."a"

# Seeds the draw, once.
function opx_seed_ids() {
  if (OPX_SEEDED) {
    return
  }
  if (seed == "") {
    srand()
  } else {
    srand(seed)
  }
  OPX_SEEDED = 1
}

# Five characters drawn at random from the id alphabet.
function opx_draw_id(__alphabet, __id, __i) {
  __alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"
  __id = ""
  for (__i = 1; __i <= 5; __i++) {
    __id = __id substr(__alphabet, int(rand() * 64) + 1, 1)
  }
  return __id
}

# An id this program has not handed out before.
function opx_next_id(__id) {
  opx_seed_ids()
  __id = opx_draw_id()
  while (__id in OPX_IDS) {
    __id = opx_draw_id()
  }
  OPX_IDS[__id] = 1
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
