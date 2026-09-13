# One shell assignment per line binding $SP_PREFIX and the variable name of
# each of the $SP_N keys (SP_KEY_i) to the value that key reaches in the
# input object: a string as its text, a structure as compact JSON, a number
# or boolean as its text, an absent or null field as the empty string. A key
# is one name or several joined by dots, and binds them joined by
# underscores. Each value is single-quoted the way the shell reads it.
#
# Given {"id":7,"state":{"type":"closed"},"labels":{"area":["cli"]}} with
# SP_PREFIX=__close__ and the keys id, state.type, labels.area, state.at:
#
#     __close__id='7'
#     __close__state_type='closed'
#     __close__labels_area='["cli"]'
#     __close__state_at=''

# The text of s in single quotes, a quote inside it closed, escaped and
# reopened.
function shell_quote(s, __n, __part, __i, __out) {
  __n = split(s, __part, "'")
  __out = "'" __part[1]
  for (__i = 2; __i <= __n; __i++) {
    __out = __out "'\\''" __part[__i]
  }
  return __out "'"
}

# The shell text of node id: raw for a string, compact JSON otherwise,
# empty for null or an absent (-1) node.
function let_value(id) {
  if (id < 0 || J_TYPE[id] == "null") {
    return ""
  }
  if (J_TYPE[id] == "string") {
    return J_STR[id]
  }
  return json_serialize(id)
}

# The child of root under segment, or -1 when root is not an object or has
# no such key.
function let_child(root, segment) {
  if (J_TYPE[root] != "object") {
    return -1
  }
  return json_object_get(root, segment)
}

# The node the key reaches from root, walking its dot-separated segments,
# or -1 when any of them is missing.
function let_at(root, key, __segment, __count, __i, __node) {
  __count = split(key, __segment, ".")
  __node = root
  for (__i = 1; __i <= __count; __i++) {
    __node = let_child(__node, __segment[__i])
    if (__node < 0) {
      return -1
    }
  }
  return __node
}

# The variable name a key binds: its segments joined by underscores.
function let_name(key) {
  gsub(/\./, "_", key)
  return key
}

{ J_BUF = J_BUF $0 "\n" }

END {
  root = json_doc()
  for (i = 0; i < ENVIRON["SP_N"] + 0; i++) {
    key = ENVIRON["SP_KEY_" i]
    printf "%s%s=%s\n", ENVIRON["SP_PREFIX"], let_name(key), shell_quote(let_value(let_at(root, key)))
  }
}
