# jq's unique: the array sorted by jq's value ordering, duplicates removed.
#
# Four stages, one function each. unique_rank places a value's type in jq's
# precedence (null < false < true < numbers < strings < arrays < objects);
# unique_cmp orders two values by rank, breaking ties with the per-type
# comparison functions below it; unique_sort orders the array's elements by
# unique_cmp; unique_emit prints them, collapsing each run of equal values
# to its first.

# A node's rank in jq's type precedence. false and true get ranks of their
# own, so booleans are fully ordered here and need no per-type comparison.
function unique_rank(id, __t) {
  __t = J_TYPE[id]
  if (__t == "null") {
    return 0
  }
  if (__t == "boolean") {
    if (J_RAW[id] == "true") {
      return 2
    }
    return 1
  }
  if (__t == "number") {
    return 3
  }
  if (__t == "string") {
    return 4
  }
  if (__t == "array") {
    return 5
  }
  return 6
}

# jq's value ordering over two nodes: negative, zero, or positive as a
# sorts before, ties with, or after b. A rank difference decides across
# types; within a type, the type's own comparison decides.
function unique_cmp(a, b, __ra, __rb) {
  __ra = unique_rank(a)
  __rb = unique_rank(b)
  if (__ra != __rb) {
    return __ra - __rb
  }
  if (J_TYPE[a] == "number") {
    return unique_cmp_number(a, b)
  }
  if (J_TYPE[a] == "string") {
    return unique_cmp_string(a, b)
  }
  if (J_TYPE[a] == "array") {
    return unique_cmp_array(a, b)
  }
  if (J_TYPE[a] == "object") {
    return unique_cmp_object(a, b)
  }
  return 0
}

# By numeric value, never by lexeme: the +0 coercions mean 1.0 and 1 tie
# (and so collapse as duplicates), exactly as they do under jq.
function unique_cmp_number(a, b, __x, __y) {
  __x = J_RAW[a] + 0
  __y = J_RAW[b] + 0
  if (__x < __y) {
    return -1
  }
  if (__x > __y) {
    return 1
  }
  return 0
}

# By the decoded string, byte for byte. UTF-8 bytes order the same way
# codepoints do, which is the order jq sorts strings in.
function unique_cmp_string(a, b) {
  if (J_STR[a] < J_STR[b]) {
    return -1
  }
  if (J_STR[a] > J_STR[b]) {
    return 1
  }
  return 0
}

# Element by element; a shared prefix leaves the shorter array first.
function unique_cmp_array(a, b, __i, __c) {
  for (__i = 1; __i <= J_N[a] && __i <= J_N[b]; __i++) {
    __c = unique_cmp(J_CHILD[a, __i], J_CHILD[b, __i])
    if (__c != 0) {
      return __c
    }
  }
  return J_N[a] - J_N[b]
}

# The way jq compares objects: sorted key lists first (a shared prefix
# leaves the shorter first), then values in that key order.
function unique_cmp_object(a, b, __ka, __kb, __na, __nb, __i, __c) {
  __na = json_sorted_keys(a, __ka)
  __nb = json_sorted_keys(b, __kb)
  for (__i = 1; __i <= __na && __i <= __nb; __i++) {
    if (__ka[__i] < __kb[__i]) {
      return -1
    }
    if (__ka[__i] > __kb[__i]) {
      return 1
    }
  }
  if (__na != __nb) {
    return __na - __nb
  }
  for (__i = 1; __i <= __na; __i++) {
    __c = unique_cmp(json_object_get(a, __ka[__i]), json_object_get(b, __kb[__i]))
    if (__c != 0) {
      return __c
    }
  }
  return 0
}

# The array's children sorted into ids[1..n] (insertion sort; POSIX awk has
# no builtin one). Returns n.
function unique_sort(root, ids, __i, __j, __id) {
  for (__i = 1; __i <= J_N[root]; __i++) {
    __id = J_CHILD[root, __i]
    for (__j = __i - 1; __j >= 1 && unique_cmp(ids[__j], __id) > 0; __j--) {
      ids[__j + 1] = ids[__j]
    }
    ids[__j + 1] = __id
  }
  return J_N[root]
}

# The inside of the answer: the sorted ids serialized, each run of ties
# collapsed to its first.
function unique_emit(ids, n, __out, __sep, __i) {
  __out = ""
  __sep = ""
  for (__i = 1; __i <= n; __i++) {
    if (__i > 1 && unique_cmp(ids[__i - 1], ids[__i]) == 0) {
      continue
    }
    __out = __out __sep json_serialize(ids[__i])
    __sep = ","
  }
  return __out
}

{ J_BUF = J_BUF $0 "\n" }
END {
  root = json_doc()
  n = unique_sort(root, ids)
  print "[" unique_emit(ids, n) "]"
}
