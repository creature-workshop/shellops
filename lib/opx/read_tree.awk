# read_tree.awk -- an OPX document, laid out as mapping.awk says, read a
# line at a time into the structs node table. Shared by every translator out
# of OPX. The root's role is not part of the value and is dropped. Loaded
# after the structs JSON runtime, lines.awk and mapping.awk. Dies, naming
# the line, on one that is no node or that sits deeper than its place in
# the tree allows.
#
# A program calls opx_read_line on every line and opx_read_root once they are
# all read. While reading, OPEN[depth] is the node the lines at depth+1
# attach to, and ENTRY_NAME[depth] the key of the entry open at depth, whose
# "value" child attaches to the node above the entry instead.

# Dies naming the line that cannot be read.
function refuse(why) {
  printf "opx: line %d: %s: %s\n", NR, why, $0 > "/dev/stderr"
  FAILED = 1
  exit 3
}

# A fresh node holding a bare scalar as the document wrote it.
function literal_node(type, lexeme, __id) {
  __id = json_new(type)
  J_RAW[__id] = lexeme
  return __id
}

# The JSON node a leaf line holds.
function leaf_node(line, __type) {
  __type = opx_type(line)
  if (__type == "string") {
    return json_string_node(opx_value(line))
  }
  if (__type == "int" || __type == "number") {
    return literal_node("number", opx_value(line))
  }
  if (__type == "bool") {
    return literal_node("boolean", opx_value(line))
  }
  if (__type == "null") {
    return json_null_node()
  }
  if (__type == "object" || __type == "array") {
    return json_new(__type)
  }
  refuse("a leaf of a type the mapping does not know")
}

# The JSON node a line holds: a leaf's value, or an object for a composite,
# which becomes an array when its first child is an item.
function line_node(line) {
  if (opx_is_leaf(line)) {
    return leaf_node(line)
  }
  return json_new("object")
}

# Attaches node under parent: as the next element when it is an item, which
# makes the parent an array, and under its role otherwise.
function attach(parent, role, node) {
  if (role == opx_item_role()) {
    J_TYPE[parent] = "array"
    json_array_append(parent, node)
    return
  }
  json_object_append(parent, role, node)
}

# Reads a line under an open entry: its name is kept, and its value attaches
# to the node above the entry under that name.
function read_entry_child(line, depth, role, __node) {
  if (role == opx_name_role()) {
    ENTRY_NAME[depth - 1] = opx_value(line)
    return
  }
  __node = line_node(line)
  json_object_append(OPEN[depth - 2], ENTRY_NAME[depth - 1], __node)
  OPEN[depth] = __node
}

# Reads a line that opens an entry: the lines under it attach past it.
function read_entry(depth) {
  IS_ENTRY[depth] = 1
  ENTRY_NAME[depth] = ""
}

# Reads any other line: a node attached under the one open above it.
function read_node(line, depth, role, __node) {
  __node = line_node(line)
  if (depth == 0) {
    ROOT = __node
  } else {
    attach(OPEN[depth - 1], role, __node)
  }
  OPEN[depth] = __node
}

# Reads one line into the tree.
function opx_read_line(line, __depth, __role) {
  if (!opx_is_node(line)) {
    refuse("not an OPX node")
  }
  __depth = opx_depth(line)
  __role = opx_role(line)
  if ((LINES_READ == 0) != (__depth == 0) || __depth > DEEPEST + 1) {
    refuse("out of place in the tree")
  }
  DEEPEST = __depth
  LINES_READ++
  IS_ENTRY[__depth] = 0

  if (__depth > 0 && IS_ENTRY[__depth - 1]) {
    read_entry_child(line, __depth, __role)
  } else if (__role == opx_entry_role() && !opx_is_leaf(line)) {
    read_entry(__depth)
  } else {
    read_node(line, __depth, __role)
  }
}

# The node the document's root holds. Dies when no line was read.
function opx_read_root() {
  if (FAILED) {
    exit 3
  }
  if (LINES_READ == 0) {
    printf "opx: an empty document holds no value\n" > "/dev/stderr"
    exit 3
  }
  return ROOT
}
