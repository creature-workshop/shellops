# The JSON document on stdin as an OPX document, laid out as mapping.awk
# says. Loaded after the structs JSON runtime, emit.awk and mapping.awk.
#
#   -v root=<role>   the root node's role ("value" when not given)
#
#   {"a":[1,"x"]}  ->  aaaaa 0.value
#                      aaaab 1.a
#                      aaaac 2.item:int.1
#                      aaaad 2.item:string."x"

# The OPX type of a number: "int" when it is written as one.
function number_type(lexeme) {
  if (lexeme ~ /^-?[0-9]+$/) {
    return "int"
  }
  return "number"
}

# Prints one object member: under its key when the key can be a role, and as
# an entry holding the key and the value when it cannot.
function emit_member(key, child, depth) {
  if (opx_key_is_role(key)) {
    emit_value(child, depth, key)
    return
  }
  opx_emit_composite(depth, opx_entry_role())
  opx_emit_leaf(depth + 1, opx_name_role(), "string", key)
  emit_value(child, depth + 1, opx_value_role())
}

# Prints an object: its members in the order the document had them.
function emit_object(id, depth, role, __i) {
  if (J_N[id] == 0) {
    opx_emit_leaf(depth, role, "object", "empty")
    return
  }
  opx_emit_composite(depth, role)
  for (__i = 1; __i <= J_N[id]; __i++) {
    emit_member(J_KEY[id, __i], J_CHILD[id, __i], depth + 1)
  }
}

# Prints an array: one item per element.
function emit_array(id, depth, role, __i) {
  if (J_N[id] == 0) {
    opx_emit_leaf(depth, role, "array", "empty")
    return
  }
  opx_emit_composite(depth, role)
  for (__i = 1; __i <= J_N[id]; __i++) {
    emit_value(J_CHILD[id, __i], depth + 1, opx_item_role())
  }
}

# Prints a number, a boolean or a null, its text as the document wrote it.
function emit_literal(id, depth, role) {
  if (J_TYPE[id] == "number") {
    opx_emit_leaf(depth, role, number_type(J_RAW[id]), J_RAW[id])
  } else if (J_TYPE[id] == "boolean") {
    opx_emit_leaf(depth, role, "bool", J_RAW[id])
  } else {
    opx_emit_leaf(depth, role, "null", "null")
  }
}

# Prints the node id, and everything under it, at depth under role.
function emit_value(id, depth, role) {
  if (J_TYPE[id] == "object") {
    emit_object(id, depth, role)
  } else if (J_TYPE[id] == "array") {
    emit_array(id, depth, role)
  } else if (J_TYPE[id] == "string") {
    opx_emit_leaf(depth, role, "string", J_STR[id])
  } else {
    emit_literal(id, depth, role)
  }
}

{ J_BUF = J_BUF $0 "\n" }

END {
  emit_value(json_doc(), 0, root == "" ? opx_value_role() : root)
}
