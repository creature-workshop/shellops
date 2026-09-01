# ops.awk -- what every op program leans on: its document, its path, its
# values, all already checked.

# The document the op's input rule accumulated, parsed -- or the process
# dies naming the parse error.
function json_doc() {
  return json_must(json_parse_doc(json_buf()))
}

# json_doc, required to be an array -- the jq verbs the array ops mirror
# all error on anything else, so the process dies speaking as <op>.
function json_doc_array(op, __root) {
  __root = json_doc()
  if (J_TYPE[__root] != "array") {
    json_must(json_fail(op ": expected an array, got " J_TYPE[__root]))
  }
  return __root
}

# The node at the path an op received via $SP_PATH, or -1 for absent. Dies
# on a path the backend does not speak.
function json_doc_path(root, __n) {
  __n = json_path_parse(ENVIRON["SP_PATH"])
  if (__n < 0) {
    json_must(json_fail("unsupported path: " ENVIRON["SP_PATH"]))
  }
  return json_get(root, __n)
}

# The i-th value an op received: SP_VAL_<i>, parsed as JSON when
# SP_ISJSON_<i> says it is one and wrapped as a string otherwise.
function json_env_value(i) {
  if (ENVIRON["SP_ISJSON_" i] == "1") {
    J_POS = 1
    return json_must(json_parse(ENVIRON["SP_VAL_" i]))
  }
  return json_string_node(ENVIRON["SP_VAL_" i])
}
