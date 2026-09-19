# lines.awk -- what one line of an OPX document is, shared by every awk
# program that reads OPX so no two of them split a line differently.
#
# An OPX document is a tree, one node per line. A composite node is
# "<id> <depth>.<role>" and its children are the lines at depth+1 that follow
# it; a leaf is "<id> <depth>.<role>:<type>.<value>" and has none. A string
# value is double-quoted with \" \\ \n \t \r escaped; every other type's
# value is bare.
#
#   aaaac 2.read:string."lib/a.sh"
#   opx_id -> aaaac   opx_depth -> 2   opx_role -> read
#   opx_type -> string   opx_value -> lib/a.sh

# The node's id: everything before the first space.
function opx_id(line) {
  return substr(line, 1, index(line, " ") - 1)
}

# The line past its id: "<depth>.<role>" and, on a leaf, ":<type>.<value>".
function opx_body(line) {
  return substr(line, index(line, " ") + 1)
}

# The node's depth in the tree, the root at 0.
function opx_depth(line, __body) {
  __body = opx_body(line)
  return substr(__body, 1, index(__body, ".") - 1) + 0
}

# The line past its depth: "<role>" and, on a leaf, ":<type>.<value>".
function opx_node(line, __body) {
  __body = opx_body(line)
  return substr(__body, index(__body, ".") + 1)
}

# Whether the line is a leaf. A role holds no colon, so the first one on the
# line opens the leaf's type.
function opx_is_leaf(line) {
  return index(opx_node(line), ":") > 0
}

# The node's role.
function opx_role(line, __node) {
  __node = opx_node(line)
  if (index(__node, ":") == 0) {
    return __node
  }
  return substr(__node, 1, index(__node, ":") - 1)
}

# A leaf past its role: "<type>.<value>".
function opx_typed(line, __node) {
  __node = opx_node(line)
  return substr(__node, index(__node, ":") + 1)
}

# A leaf's type, or nothing for a composite.
function opx_type(line, __typed) {
  if (!opx_is_leaf(line)) {
    return ""
  }
  __typed = opx_typed(line)
  return substr(__typed, 1, index(__typed, ".") - 1)
}

# A leaf's value as written: quoted and escaped for a string, bare otherwise.
function opx_raw_value(line, __typed) {
  __typed = opx_typed(line)
  return substr(__typed, index(__typed, ".") + 1)
}

# A leaf's value: a string unquoted and unescaped, any other type as written.
function opx_value(line, __raw) {
  __raw = opx_raw_value(line)
  if (opx_type(line) != "string") {
    return __raw
  }
  return opx_unescape(substr(__raw, 2, length(__raw) - 2))
}

# Whether the line is a well-formed node of either kind.
function opx_is_node(line) {
  return line ~ /^[a-zA-Z0-9_-]+ [0-9]+\.[a-z][a-z0-9-]*(:[a-z][a-z0-9-]*\..*)?$/
}

# The character an escape's letter names, or the letter itself for \" and \\.
function opx_escaped_char(letter) {
  if (letter == "n") {
    return "\n"
  }
  if (letter == "t") {
    return "\t"
  }
  if (letter == "r") {
    return "\r"
  }
  return letter
}

# The text an escaped string value holds.
function opx_unescape(s, __out, __i, __c) {
  __out = ""
  for (__i = 1; __i <= length(s); __i++) {
    __c = substr(s, __i, 1)
    if (__c == "\\") {
      __i++
      __c = opx_escaped_char(substr(s, __i, 1))
    }
    __out = __out __c
  }
  return __out
}
