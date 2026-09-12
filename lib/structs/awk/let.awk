# One shell assignment per line binding $SP_PREFIX + key to the value at
# each of the $SP_N keys (SP_KEY_i) of the input object: a string as its
# text, a structure as compact JSON, a number or boolean as its text, an
# absent or null field as the empty string. Each value is single-quoted
# the way the shell reads it.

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

# The child of root under key, or -1 when root is not an object or has no
# such key.
function let_child(root, key) {
  if (J_TYPE[root] != "object") {
    return -1
  }
  return json_object_get(root, key)
}

{ J_BUF = J_BUF $0 "\n" }

END {
  root = json_doc()
  for (i = 0; i < ENVIRON["SP_N"] + 0; i++) {
    key = ENVIRON["SP_KEY_" i]
    printf "%s%s=%s\n", ENVIRON["SP_PREFIX"], key, shell_quote(let_value(let_child(root, key)))
  }
}
