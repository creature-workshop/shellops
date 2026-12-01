# Prints a table of the areas a release touched, as a tree in alphabetical
# order.
#
# Each input line is one review: its number, then its labels, separated by
# spaces. A label that starts with the prefix in `area_prefix` is an area,
# and its name is a path: area/lib.forge is forge under lib. A review counts
# once for an area and once for each area above it.
#
# The output is a header row, a rule under it, one row for each area, and a
# totals row between two rules. An area under another is drawn with the
# branch characters of a tree. A row has the name of the area, the number
# of reviews that touched it, and a bar for their share of all the reviews.
# The totals row counts every review, whether it touched an area or not.
# `review_noun` is what the forge calls a review, and the header of the
# count column is made from it.
#
#   745 area/cli area/lib.forge
#   746 area/lib.forge type/fix
#   ->  Area         MRs    Heatmap
#       (a rule of dashes as wide as the table)
#       cli          1      ██████████░░░░░░░░░░
#       lib          2      ████████████████████
#       └── forge    2      ████████████████████
#       (a rule)
#       Total        2      ████████████████████
#       (a rule)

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

# The node above a node, and nothing for a node at the top.
function parent_of(node, __parts, __depth, __i, __parent) {
  __depth = split(node, __parts, SEPARATOR_PATTERN)
  __parent = ""
  for (__i = 1; __i < __depth; __i++) {
    __parent = (__i == 1) ? __parts[__i] : __parent SEPARATOR __parts[__i]
  }
  return __parent
}

# Records, for each node that has children, which child is drawn last. Reads
# ORDERED, so the nodes are in tree order first.
function mark_last_children(__i) {
  for (__i = 1; __i <= NODES; __i++) {
    LAST_CHILD[parent_of(ORDERED[__i])] = ORDERED[__i]
  }
}

# Whether a node is the last one drawn under its parent.
function is_last_child(node) {
  return LAST_CHILD[parent_of(node)] == node
}

# What is drawn in front of a node for the node above it: a line going down
# while that node has more children to come, and nothing after its last.
function line_past(ancestor) {
  return is_last_child(ancestor) ? TREE_BLANK : TREE_LINE
}

# The branch that joins a node to the node above it.
function branch_to(node) {
  return is_last_child(node) ? TREE_LAST : TREE_BRANCH
}

# The name of a node as the tree draws it: a node at the top is its name
# alone, and a node under another has a branch in front of it.
#
#   lib            ->  lib
#   lib.forge      ->  ├── forge
#   lib.releases   ->  └── releases
function label_of(node, __parts, __depth, __i, __ancestor, __label) {
  __depth = split(node, __parts, SEPARATOR_PATTERN)
  if (__depth == 1) {
    return node
  }

  __ancestor = __parts[1]
  __label = ""
  for (__i = 2; __i < __depth; __i++) {
    __ancestor = __ancestor SEPARATOR __parts[__i]
    __label = __label line_past(__ancestor)
  }
  return __label branch_to(node) __parts[__depth]
}

# How many columns the label of a node takes. The tree characters are more
# than one byte each, so the length of the label is not its width.
function label_width(node, __parts, __depth) {
  __depth = split(node, __parts, SEPARATOR_PATTERN)
  return TREE_WIDTH * (__depth - 1) + length(__parts[__depth])
}

# A text followed by spaces up to a width, given the columns the text takes.
function padded(text, columns, width) {
  return text repeated(" ", width - columns)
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

# The header of the count column: the first letter of each word of what the
# forge calls a review, in upper case, and an s. "merge request" -> "MRs".
function count_header(__words, __count, __i, __out) {
  __count = split(review_noun, __words, " ")
  __out = ""
  for (__i = 1; __i <= __count; __i++) {
    __out = __out toupper(substr(__words[__i], 1, 1))
  }
  return __out "s"
}

# The longer of two lengths.
function longer(a, b) {
  return a > b ? a : b
}

# The width of the area column: the longest of its header, the label of the
# totals row and the indented names.
function area_width(__i, __width, __length) {
  __width = longer(length(HEADER_AREA), length(TOTAL))
  for (__i = 1; __i <= NODES; __i++) {
    __length = label_width(NODE[__i])
    if (__length > __width) {
      __width = __length
    }
  }
  return __width
}

# The width of the count column: the longest of its header, the total and
# the counts.
function count_width(__i, __width) {
  __width = longer(length(count_header()), length(REVIEWS ""))
  for (__i = 1; __i <= NODES; __i++) {
    if (length(COUNT[NODE[__i]] "") > __width) {
      __width = length(COUNT[NODE[__i]] "")
    }
  }
  return __width
}

# One row of the table: the area and the count, each as wide as its column,
# then the heatmap. The area takes the number of columns given.
function row_of(area, columns, count, heatmap) {
  return padded(area, columns, AREA_WIDTH) GAP sprintf("%-" COUNT_WIDTH "s", count) GAP heatmap
}

# The row of a node.
function node_row(node) {
  return row_of(label_of(node), label_width(node), COUNT[node], bar_of(COUNT[node]))
}

# A row whose first cell is plain text: the header or the totals.
function plain_row(text, count, heatmap) {
  return row_of(text, length(text), count, heatmap)
}

# A rule as wide as the table.
function rule() {
  return repeated(RULE, AREA_WIDTH + COUNT_WIDTH + BAR_WIDTH + 2 * length(GAP))
}

# Prints the totals row between two rules: every review, and a full bar.
function print_total() {
  print rule()
  print plain_row(TOTAL, REVIEWS, bar_of(REVIEWS))
  print rule()
}

# Prints the table: the header, a rule, every node in tree order, and the
# totals row. Prints nothing when no review touched an area.
function print_table(__i) {
  if (NODES == 0) {
    return
  }

  sort_nodes()
  mark_last_children()
  AREA_WIDTH = area_width()
  COUNT_WIDTH = count_width()

  print plain_row(HEADER_AREA, count_header(), HEADER_HEATMAP)
  print rule()
  for (__i = 1; __i <= NODES; __i++) {
    print node_row(ORDERED[__i])
  }
  print_total()
}

BEGIN {
  SEPARATOR = "."
  SEPARATOR_PATTERN = "[.]"
  BAR_WIDTH = 20
  FILLED = "█"
  EMPTY = "░"
  GAP = "    "
  RULE = "-"
  HEADER_AREA = "Area"
  HEADER_HEATMAP = "Heatmap"
  TOTAL = "Total"
  TREE_BRANCH = "├── "
  TREE_LAST = "└── "
  TREE_LINE = "│   "
  TREE_BLANK = "    "
  TREE_WIDTH = 4
}

END {
  print_table()
}

{ main($0) }
