# Prints the areas a release touched as a tree, in alphabetical order.
#
# Each input line is one review: its reference, then its labels, separated
# by spaces. A label that starts with the prefix in `area_prefix` is an
# area, and its name is a path: area/lib.forge is forge under lib. A review
# counts once for an area and once for each area above it.
#
# Each output line is one node: its name, the number of reviews that touched
# it, and a bar for their share of all the reviews. A node with no children
# also names its reviews when it has NAMED or fewer.
#
#   !745 area/cli area/lib.forge
#   !746 area/lib.forge type/fix
#   ->  cli      1  ██████████░░░░░░░░░░  !745
#       lib      2  ████████████████████
#         forge  2  ████████████████████  !745 !746

function main(line, __fields, __count, __i) {
  __count = split(line, __fields, " ")
  if (__count == 0) {
    return
  }

  REVIEWS++
  for (__i = 2; __i <= __count; __i++) {
    if (is_area(__fields[__i])) {
      touch_area(area_path(__fields[__i]), __fields[1])
    }
  }
}

# Whether a label names an area.
function is_area(label) {
  return index(label, area_prefix) == 1
}

# The path of an area label: "area/lib.forge" -> "lib.forge".
function area_path(label) {
  return substr(label, length(area_prefix) + 1)
}

# Counts the review for the area at path and for each area above it.
function touch_area(path, review, __parts, __depth, __i, __node) {
  __depth = split(path, __parts, SEPARATOR_PATTERN)
  __node = ""
  for (__i = 1; __i <= __depth; __i++) {
    if (__i > 1) {
      HAS_CHILDREN[__node] = 1
    }
    __node = (__i == 1) ? __parts[__i] : __node SEPARATOR __parts[__i]
    touch_node(__node, review)
  }
}

# Counts the review for one node, once however many labels put it there.
function touch_node(node, review) {
  if (!(node in COUNT)) {
    NODES++
    NODE[NODES] = node
    COUNT[node] = 0
  }
  if (!((node, review) in TOUCHED)) {
    TOUCHED[node, review] = 1
    COUNT[node]++
    TOUCHED_BY[node, COUNT[node]] = review
  }
}

# Puts the nodes in tree order in ORDERED[1..NODES], by insertion: a node
# comes before its children, and nodes under one parent are in alphabetical
# order.
function sort_nodes(__i, __place) {
  for (__i = 1; __i <= NODES; __i++) {
    __place = __i
    while (__place > 1 && tree_key(NODE[__i]) < tree_key(ORDERED[__place - 1])) {
      ORDERED[__place] = ORDERED[__place - 1]
      __place--
    }
    ORDERED[__place] = NODE[__i]
  }
}

# The text a node is ordered by: its path with a space between the names.
# A space orders before every character of a name, so "lib forge" comes
# before "lib-extra", and a node's children follow it directly.
function tree_key(node, __key) {
  __key = node
  gsub(/\./, " ", __key)
  return __key ""
}

# The name of the node under its parent, indented two spaces for each area
# above it.
function label_of(node, __parts, __depth) {
  __depth = split(node, __parts, SEPARATOR_PATTERN)
  return repeated("  ", __depth - 1) __parts[__depth]
}

# The text repeated a number of times.
function repeated(text, times, __out, __i) {
  __out = ""
  for (__i = 1; __i <= times; __i++) {
    __out = __out text
  }
  return __out
}

# The bar for a count: the share of all the reviews, on BAR_WIDTH cells. A
# node that a review touched has at least one cell filled.
function bar_of(count, __filled) {
  __filled = int(count * BAR_WIDTH / REVIEWS + 0.5)
  if (count > 0 && __filled == 0) {
    __filled = 1
  }
  return repeated(FILLED, __filled) repeated(EMPTY, BAR_WIDTH - __filled)
}

# The number in a review reference: "!745" -> 745.
function review_number(review, __digits) {
  __digits = review
  gsub(/[^0-9]/, "", __digits)
  return __digits + 0
}

# The references of the reviews that touched the node, the lowest number
# first, with a space between two of them.
function reviews_of(node, __sorted, __i, __place, __out) {
  for (__i = 1; __i <= COUNT[node]; __i++) {
    __place = __i
    while (__place > 1 && review_number(TOUCHED_BY[node, __i]) < review_number(__sorted[__place - 1])) {
      __sorted[__place] = __sorted[__place - 1]
      __place--
    }
    __sorted[__place] = TOUCHED_BY[node, __i]
  }

  __out = __sorted[1]
  for (__i = 2; __i <= COUNT[node]; __i++) {
    __out = __out " " __sorted[__i]
  }
  return __out
}

# Whether the node's line names its reviews.
function names_reviews(node) {
  return !(node in HAS_CHILDREN) && COUNT[node] <= NAMED
}

# The width of the name column: the longest indented name.
function name_width(__i, __width, __length) {
  __width = 0
  for (__i = 1; __i <= NODES; __i++) {
    __length = length(label_of(NODE[__i]))
    if (__length > __width) {
      __width = __length
    }
  }
  return __width
}

# The width of the count column: the digits of the largest count.
function count_width(__i, __width) {
  __width = 1
  for (__i = 1; __i <= NODES; __i++) {
    if (length(COUNT[NODE[__i]] "") > __width) {
      __width = length(COUNT[NODE[__i]] "")
    }
  }
  return __width
}

# Prints one node's line.
function print_node(node, names, counts, __line) {
  __line = sprintf("%-" names "s  %" counts "d  %s", label_of(node), COUNT[node], bar_of(COUNT[node]))
  if (names_reviews(node)) {
    __line = __line "  " reviews_of(node)
  }
  print __line
}

# Prints every node in tree order.
function print_tree(__i, __names, __counts) {
  sort_nodes()
  __names = name_width()
  __counts = count_width()
  for (__i = 1; __i <= NODES; __i++) {
    print_node(ORDERED[__i], __names, __counts)
  }
}

BEGIN {
  SEPARATOR = "."
  SEPARATOR_PATTERN = "[.]"
  BAR_WIDTH = 20
  NAMED = 3
  FILLED = "█"
  EMPTY = "░"
}

END {
  print_tree()
}

{ main($0) }
