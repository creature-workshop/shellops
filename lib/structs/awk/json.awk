# json.awk -- the awk backend's JSON engine, as shared functions.
#
# DEFS-ONLY in the awk sense (see awk composition rules): functions here, no
# rules, so every op program loads it with a second -f and adds its own input
# rule and END block. The op files beside this one are those programs; the
# shell runner (lib/structs/backend_awk.sh) names this pair on every call.
#
# The parsed document is a table of nodes, one id each:
#
#   J_TYPE[id]      "object" | "array" | "string" | "number" | "boolean" | "null"
#   J_RAW[id]       the scalar's lexeme as it appeared (numbers print verbatim)
#   J_STR[id]       the decoded text of a string node
#   J_N[id]         child count of an object or array
#   J_KEY[id, i]    the i-th key of an object, decoded (insertion order kept)
#   J_CHILD[id, i]  the i-th child's id
#
# Arguments reach ops through ENVIRON (SP_* names), never -v: -v rewrites
# backslash escapes, and values here are arbitrary JSON text.
#
# Unicode: \uXXXX below 0x80 decodes to the character; at or above it the
# escape is kept as written, and re-encoding passes it through unchanged, so
# non-ASCII survives a round trip escaped rather than corrupted.

# --- error handling ---------------------------------------------------------

# Parse failures set J_ERR rather than exiting, so is_valid can answer false
# where every other op treats the input as broken and dies via json_must.
function json_fail(msg) {
  J_ERR = msg
  return -1
}

function json_must(id) {
  if (id < 0) {
    printf "structs/awk: %s\n", J_ERR > "/dev/stderr"
    exit 3
  }
  return id
}

# --- input ------------------------------------------------------------------

# The op files' input rule appends into J_BUF; this trims the one trailing
# newline that rule adds beyond the document.
function json_buf() {
  sub(/\n$/, "", J_BUF)
  return J_BUF
}

# --- parsing ----------------------------------------------------------------

# Parses one JSON value from s starting at J_POS (1-based); returns its node
# id (or -1) and leaves J_POS just past it.
function json_parse(s, __c, __id) {
  json_ws(s)
  if (J_POS > length(s)) {
    return json_fail("unexpected end of input")
  }
  __c = substr(s, J_POS, 1)
  if (__c == "{") {
    return json_parse_object(s)
  }
  if (__c == "[") {
    return json_parse_array(s)
  }
  if (__c == "\"") {
    return json_parse_string(s)
  }
  if (__c == "t" || __c == "f") {
    return json_parse_literal(s, __c == "t" ? "true" : "false", "boolean")
  }
  if (__c == "n") {
    return json_parse_literal(s, "null", "null")
  }
  return json_parse_number(s)
}

# Parses a whole document: one value with only whitespace after it.
function json_parse_doc(s, __id) {
  J_POS = 1
  J_ERR = ""
  __id = json_parse(s)
  if (__id < 0) {
    return __id
  }
  json_ws(s)
  if (J_POS <= length(s)) {
    return json_fail("trailing content after value")
  }
  return __id
}

function json_ws(s) {
  while (J_POS <= length(s) && index(" \t\n\r", substr(s, J_POS, 1)) > 0) {
    J_POS++
  }
}

function json_new(type, __id) {
  __id = ++J_NID
  J_TYPE[__id] = type
  J_N[__id] = 0
  return __id
}

function json_parse_object(s, __id) {
  __id = json_new("object")
  J_POS++
  json_ws(s)
  if (substr(s, J_POS, 1) == "}") {
    J_POS++
    return __id
  }
  while (1) {
    if (json_parse_member(s, __id) < 0) {
      return -1
    }
    json_ws(s)
    if (substr(s, J_POS, 1) == ",") {
      J_POS++
      continue
    }
    if (substr(s, J_POS, 1) == "}") {
      J_POS++
      return __id
    }
    return json_fail("expected ',' or '}' at " J_POS)
  }
}

# One `"key": value` member, appended onto the object.
function json_parse_member(s, obj, __key, __child) {
  json_ws(s)
  if (substr(s, J_POS, 1) != "\"") {
    return json_fail("expected object key at " J_POS)
  }
  __key = json_parse_string(s)
  if (__key < 0) {
    return __key
  }
  json_ws(s)
  if (substr(s, J_POS, 1) != ":") {
    return json_fail("expected ':' at " J_POS)
  }
  J_POS++
  __child = json_parse(s)
  if (__child < 0) {
    return __child
  }
  json_object_append(obj, J_STR[__key], __child)
  return __child
}

# Appends a key/child pair without looking for an existing key -- the
# parser's fast path; json_object_put is the read-modify one.
function json_object_append(obj, key, child) {
  J_N[obj]++
  J_KEY[obj, J_N[obj]] = key
  J_CHILD[obj, J_N[obj]] = child
}

function json_parse_array(s, __id, __child) {
  __id = json_new("array")
  J_POS++
  json_ws(s)
  if (substr(s, J_POS, 1) == "]") {
    J_POS++
    return __id
  }
  while (1) {
    __child = json_parse(s)
    if (__child < 0) {
      return __child
    }
    J_N[__id]++
    J_CHILD[__id, J_N[__id]] = __child
    json_ws(s)
    if (substr(s, J_POS, 1) == ",") {
      J_POS++
      continue
    }
    if (substr(s, J_POS, 1) == "]") {
      J_POS++
      return __id
    }
    return json_fail("expected ',' or ']' at " J_POS)
  }
}

function json_parse_string(s, __id, __out, __c, __piece) {
  __id = json_new("string")
  J_POS++
  __out = ""
  while (1) {
    if (J_POS > length(s)) {
      return json_fail("unterminated string")
    }
    __c = substr(s, J_POS, 1)
    if (__c == "\"") {
      J_POS++
      J_STR[__id] = __out
      return __id
    }
    if (__c == "\\") {
      __piece = json_decode_escape(s)
      if (J_ERR != "") {
        return -1
      }
      __out = __out __piece
      continue
    }
    __out = __out __c
    J_POS++
  }
}

# One backslash escape, decoded: J_POS sits on the backslash coming in and
# just past the escape going out. Returns the decoded text, or "" with J_ERR
# set on a form the grammar has no name for.
function json_decode_escape(s, __esc, __code, __hex) {
  __esc = substr(s, J_POS + 1, 1)
  if (__esc == "n") {
    J_POS += 2
    return "\n"
  }
  if (__esc == "t") {
    J_POS += 2
    return "\t"
  }
  if (__esc == "r") {
    J_POS += 2
    return "\r"
  }
  if (__esc == "b") {
    J_POS += 2
    return "\b"
  }
  if (__esc == "f") {
    J_POS += 2
    return "\f"
  }
  if (__esc == "\"" || __esc == "\\" || __esc == "/") {
    J_POS += 2
    return __esc
  }
  if (__esc == "u") {
    __hex = substr(s, J_POS + 2, 4)
    __code = json_hex4(__hex)
    if (__code < 0) {
      json_fail("bad \\u escape at " J_POS)
      return ""
    }
    J_POS += 6
    if (__code < 128) {
      return sprintf("%c", __code)
    }
    return "\\u" __hex
  }
  json_fail("bad escape '\\" __esc "' at " J_POS)
  return ""
}

function json_hex4(h, __i, __c, __v, __n) {
  if (length(h) < 4) {
    return -1
  }
  __v = 0
  for (__i = 1; __i <= 4; __i++) {
    __c = tolower(substr(h, __i, 1))
    __n = index("0123456789abcdef", __c)
    if (__n == 0) {
      return -1
    }
    __v = __v * 16 + (__n - 1)
  }
  return __v
}

function json_parse_literal(s, word, type, __id) {
  if (substr(s, J_POS, length(word)) != word) {
    return json_fail("bad literal at " J_POS)
  }
  __id = json_new(type)
  J_RAW[__id] = word
  J_POS += length(word)
  return __id
}

function json_parse_number(s, __id, __start, __c) {
  __start = J_POS
  __c = substr(s, J_POS, 1)
  if (__c == "-") {
    J_POS++
  }
  if (substr(s, J_POS, 1) !~ /[0-9]/) {
    return json_fail("bad value at " __start)
  }
  while (J_POS <= length(s) && substr(s, J_POS, 1) ~ /[0-9eE+.\-]/) {
    J_POS++
  }
  __id = json_new("number")
  J_RAW[__id] = substr(s, __start, J_POS - __start)
  return __id
}

# --- serializing ------------------------------------------------------------

# One compact line, insertion order kept, numbers verbatim.
function json_serialize(id, __out, __i) {
  if (J_TYPE[id] == "object") {
    __out = "{"
    for (__i = 1; __i <= J_N[id]; __i++) {
      if (__i > 1) {
        __out = __out ","
      }
      __out = __out json_encode_string(J_KEY[id, __i]) ":" json_serialize(J_CHILD[id, __i])
    }
    return __out "}"
  }
  if (J_TYPE[id] == "array") {
    __out = "["
    for (__i = 1; __i <= J_N[id]; __i++) {
      if (__i > 1) {
        __out = __out ","
      }
      __out = __out json_serialize(J_CHILD[id, __i])
    }
    return __out "]"
  }
  if (J_TYPE[id] == "string") {
    return json_encode_string(J_STR[id])
  }
  return J_RAW[id]
}

# A decoded-past-ASCII \uXXXX kept by the parser starts with a lone backslash
# followed by u; re-escaping the backslash would corrupt it, so those pass
# through. Everything else follows the JSON string grammar.
function json_encode_string(s, __out, __i, __c, __code) {
  __out = "\""
  __i = 1
  while (__i <= length(s)) {
    __c = substr(s, __i, 1)
    if (__c == "\\" && substr(s, __i + 1, 1) == "u") {
      __out = __out substr(s, __i, 6)
      __i += 6
      continue
    }
    if (__c == "\\") {
      __out = __out "\\\\"
    } else if (__c == "\"") {
      __out = __out "\\\""
    } else if (__c == "\n") {
      __out = __out "\\n"
    } else if (__c == "\t") {
      __out = __out "\\t"
    } else if (__c == "\r") {
      __out = __out "\\r"
    } else if (__c == "\b") {
      __out = __out "\\b"
    } else if (__c == "\f") {
      __out = __out "\\f"
    } else {
      __code = json_ord(__c)
      if (__code < 32) {
        __out = __out sprintf("\\u%04x", __code)
      } else {
        __out = __out __c
      }
    }
    __i++
  }
  return __out "\""
}

function json_ord(c, __i) {
  if (J_ORD_READY != 1) {
    for (__i = 1; __i < 128; __i++) {
      J_ORD[sprintf("%c", __i)] = __i
    }
    J_ORD_READY = 1
  }
  return (c in J_ORD) ? J_ORD[c] : 128
}

# --- paths ------------------------------------------------------------------

# Parses a jq-style path into J_SEG[1..n]: `.key`, `."quoted key"` and `[N]`
# segments, in any mix; `.` alone is the empty path. Returns the segment
# count, or -1 on a form the backend does not speak. Index segments arrive
# as "#N" so a numeric object key cannot be mistaken for one.
function json_path_parse(p, __n, __i, __c, __seg, __q) {
  __n = 0
  __i = 1
  if (p == ".") {
    return 0
  }
  while (__i <= length(p)) {
    __c = substr(p, __i, 1)
    if (__c == ".") {
      __i++
      if (substr(p, __i, 1) == "\"") {
        __q = index(substr(p, __i + 1), "\"")
        if (__q == 0) {
          return -1
        }
        __seg = substr(p, __i + 1, __q - 1)
        __i += __q + 1
      } else {
        __seg = ""
        while (__i <= length(p) && substr(p, __i, 1) ~ /[A-Za-z0-9_-]/) {
          __seg = __seg substr(p, __i, 1)
          __i++
        }
        if (__seg == "") {
          return -1
        }
      }
      J_SEG[++__n] = __seg
      continue
    }
    if (__c == "[") {
      __q = index(substr(p, __i), "]")
      if (__q == 0) {
        return -1
      }
      __seg = substr(p, __i + 1, __q - 2)
      if (__seg !~ /^[0-9]+$/) {
        return -1
      }
      J_SEG[++__n] = "#" __seg
      __i += __q
      continue
    }
    return -1
  }
  return __n
}

# The node at J_SEG[1..n] under root, or -1 when the path walks off the
# document (jq's null).
function json_get(root, n, __i, __id, __j, __seg) {
  __id = root
  for (__i = 1; __i <= n; __i++) {
    __seg = J_SEG[__i]
    if (substr(__seg, 1, 1) == "#" && J_TYPE[__id] == "array") {
      __j = substr(__seg, 2) + 1
      if (__j > J_N[__id]) {
        return -1
      }
      __id = J_CHILD[__id, __j]
      continue
    }
    if (J_TYPE[__id] != "object") {
      return -1
    }
    __id = json_object_get(__id, __seg)
    if (__id < 0) {
      return -1
    }
  }
  return __id
}

function json_object_get(id, key, __i) {
  for (__i = 1; __i <= J_N[id]; __i++) {
    if (J_KEY[id, __i] == key) {
      return J_CHILD[id, __i]
    }
  }
  return -1
}

# Sets J_SEG[1..n] under root to value's node, creating missing parents as
# objects the way jq's assignment does. Returns 0, or -1 when a step lands
# on a scalar that cannot carry children.
function json_set(root, n, value, __i, __id, __next, __seg, __j) {
  __id = root
  for (__i = 1; __i < n; __i++) {
    __seg = J_SEG[__i]
    if (substr(__seg, 1, 1) == "#" && J_TYPE[__id] == "array") {
      __j = substr(__seg, 2) + 1
      while (J_N[__id] < __j) {
        J_N[__id]++
        J_CHILD[__id, J_N[__id]] = json_new("null")
        J_RAW[J_CHILD[__id, J_N[__id]]] = "null"
      }
      __id = J_CHILD[__id, __j]
      continue
    }
    if (J_TYPE[__id] != "object") {
      return -1
    }
    __next = json_object_get(__id, __seg)
    if (__next < 0 || (J_TYPE[__next] != "object" && J_TYPE[__next] != "array")) {
      __next = json_new("object")
      json_object_put(__id, __seg, __next)
    }
    __id = __next
  }
  __seg = J_SEG[n]
  if (substr(__seg, 1, 1) == "#" && J_TYPE[__id] == "array") {
    __j = substr(__seg, 2) + 1
    while (J_N[__id] < __j) {
      J_N[__id]++
      J_CHILD[__id, J_N[__id]] = json_new("null")
      J_RAW[J_CHILD[__id, J_N[__id]]] = "null"
    }
    J_CHILD[__id, __j] = value
    return 0
  }
  if (J_TYPE[__id] != "object") {
    return -1
  }
  json_object_put(__id, __seg, value)
  return 0
}

function json_object_put(id, key, value, __i) {
  for (__i = 1; __i <= J_N[id]; __i++) {
    if (J_KEY[id, __i] == key) {
      J_CHILD[id, __i] = value
      return
    }
  }
  J_N[id]++
  J_KEY[id, J_N[id]] = key
  J_CHILD[id, J_N[id]] = value
}

# --- output helpers ---------------------------------------------------------

# What jq -r prints for a node: strings decoded, everything else its JSON.
# An absent node (-1) is jq's null.
function json_print_raw(id) {
  if (id < 0 || J_TYPE[id] == "null") {
    return "null"
  }
  if (J_TYPE[id] == "string") {
    return J_STR[id]
  }
  return json_serialize(id)
}

# A fresh string node holding s.
function json_string_node(s, __id) {
  __id = json_new("string")
  J_STR[__id] = s
  return __id
}

# --- op-file helpers --------------------------------------------------------

# The document every op's input rule accumulated, parsed -- or the process
# dies naming the parse error.
function json_doc() {
  return json_must(json_parse_doc(json_buf()))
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

# An object's or array's children serialized and comma-joined -- the inside
# of a "[...]".
function json_serialize_children(id, __out, __i) {
  __out = ""
  for (__i = 1; __i <= J_N[id]; __i++) {
    if (__i > 1) {
      __out = __out ","
    }
    __out = __out json_serialize(J_CHILD[id, __i])
  }
  return __out
}

# An object's keys in sorted order, filled into keys[1..n] (insertion sort;
# POSIX awk has no builtin one).
function json_sorted_keys(id, keys, __i, __j, __k) {
  for (__i = 1; __i <= J_N[id]; __i++) {
    __k = J_KEY[id, __i]
    for (__j = __i - 1; __j >= 1 && keys[__j] > __k; __j--) {
      keys[__j + 1] = keys[__j]
    }
    keys[__j + 1] = __k
  }
  return J_N[id]
}
