# Prints a table of the areas a release touched, as a tree with the areas
# that changed most first.
#
# An input line is one review or one changed file, with spaces between its
# parts. A review is the word review, its number, then its labels. A label
# that starts with the prefix in `area_prefix` is an area, and its name is a
# path: area/lib.forge is forge under lib. A review counts once for an area
# and once for each area above it. A changed file is the word change, the
# lines added to it, the lines removed from it, then the names of the areas
# it belongs to. Its lines count once for an area and once for each area
# above it.
#
# The output is a header row, a rule under it, one row for each area that a
# review touched, and a totals row between two rules. An area under another
# is drawn with the branch characters of a tree. A row has the name of the
# area, the number of reviews that touched it, the lines added and removed
# in it, and a bar for its share of all the changed lines. The totals row
# counts every review and every changed file, whether in an area or not.
# Of the areas under one parent, the one with the most lines added and
# removed is first, and two with the same number are in alphabetical order.
# `review_noun` is what the forge calls a review, and the header of the
# count column is made from it. The count and the changes are right-aligned
# under right-aligned headers, so the digits are in line down each column.
# A number of changed lines has a comma between each group of three digits.
#
#   review 745 area/cli area/lib.forge
#   review 746 area/lib.forge type/fix
#   change 12 3 lib.forge
#   change 4 0 cli
#   change 1 1
#   ->  Area         MRs    Changes    Heatmap
#       (a rule of dashes as wide as the table)
#       lib            2    +12  -3    ██████████████░░░░░░
#       └── forge      2    +12  -3    ██████████████░░░░░░
#       cli            1     +4  -0    ████░░░░░░░░░░░░░░░░
#       (a rule)
#       Total          2    +17  -4    ████████████████████
#       (a rule)

function main(line, __fields, __count) {
  __count = split(line, __fields, " ")
  if (__fields[1] == REVIEW) {
    read_review(__fields, __count)
  } else if (__fields[1] == CHANGE) {
    read_change(__fields, __count)
  }
}

# Counts one review for each area among its labels. The fields are the word
# review, the number of the review, then its labels.
function read_review(fields, count, __i) {
  REVIEWS++
  for (__i = 3; __i <= count; __i++) {
    if (is_area(fields[__i])) {
      touch_area(area_path(fields[__i]), fields[2])
    }
  }
}

# Adds the lines of one changed file to each of its areas and to the totals.
# The fields are the word change, the lines added, the lines removed, then
# the areas.
function read_change(fields, count, __i) {
  CHANGES++
  ADDED_TOTAL += fields[2]
  REMOVED_TOTAL += fields[3]
  for (__i = 4; __i <= count; __i++) {
    change_area(fields[__i], CHANGES, fields[2], fields[3])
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

# Fills nodes with the area at path and each area above it, from the top
# down, and returns how many there are: "lib.forge" -> "lib", "lib.forge".
function nodes_of(path, nodes, __parts, __depth, __i) {
  __depth = split(path, __parts, SEPARATOR_PATTERN)
  for (__i = 1; __i <= __depth; __i++) {
    nodes[__i] = (__i == 1) ? __parts[__i] : nodes[__i - 1] SEPARATOR __parts[__i]
  }
  return __depth
}

# Counts the review for the area at path and for each area above it.
function touch_area(path, review, __nodes, __depth, __i) {
  __depth = nodes_of(path, __nodes)
  for (__i = 1; __i <= __depth; __i++) {
    touch_node(__nodes[__i], review)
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

# Adds the lines of a changed file to the area at path and to each area
# above it. `change` is the number of the changed file among all of them.
function change_area(path, change, added, removed, __nodes, __depth, __i) {
  __depth = nodes_of(path, __nodes)
  for (__i = 1; __i <= __depth; __i++) {
    change_node(__nodes[__i], change, added, removed)
  }
}

# Adds the lines of a changed file to one node, once however many of the
# file's areas are under the node.
function change_node(node, change, added, removed) {
  if ((node, change) in CHANGED) {
    return
  }
  CHANGED[node, change] = 1
  ADDED[node] += added
  REMOVED[node] += removed
}

# Puts the nodes in tree order in ORDERED[1..NODES], by insertion: a node
# comes before its children, and of the nodes under one parent the one with
# the most changed lines comes first.
function sort_nodes(__i, __place) {
  for (__i = 1; __i <= NODES; __i++) {
    __place = __i
    while (__place > 1 && comes_before(NODE[__i], ORDERED[__place - 1])) {
      ORDERED[__place] = ORDERED[__place - 1]
      __place--
    }
    ORDERED[__place] = NODE[__i]
  }
}

# Whether node a is drawn above node b. A node is above every node under
# it. Two other nodes are in the order of the two nodes that contain them
# under the lowest parent they share: lib.forge and cli are in the order of
# lib and cli.
function comes_before(a, b, __a_nodes, __b_nodes, __a_depth, __b_depth, __i) {
  __a_depth = nodes_of(a, __a_nodes)
  __b_depth = nodes_of(b, __b_nodes)
  for (__i = 1; __i <= __a_depth && __i <= __b_depth; __i++) {
    if (__a_nodes[__i] != __b_nodes[__i]) {
      return sibling_comes_before(__a_nodes[__i], __b_nodes[__i])
    }
  }
  return __a_depth < __b_depth
}

# Whether node a is drawn above node b, for two nodes under one parent: the
# node with more changed lines is first, and two nodes with the same number
# are in alphabetical order.
function sibling_comes_before(a, b) {
  if (node_lines(a) != node_lines(b)) {
    return node_lines(a) > node_lines(b)
  }
  return (a "") < (b "")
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

# The lines added to and removed from a node, together.
function node_lines(node) {
  return ADDED[node] + REMOVED[node]
}

# The lines added and removed in every changed file, together.
function total_lines() {
  return ADDED_TOTAL + REMOVED_TOTAL
}

# The bar for a number of changed lines: their share of all the changed
# lines, on BAR_WIDTH cells. Any changed line fills at least one cell, and
# the bar is empty when the release changed no line.
function bar_of(lines, __filled) {
  __filled = 0
  if (total_lines() > 0) {
    __filled = int(lines * BAR_WIDTH / total_lines() + 0.5)
  }
  if (lines > 0 && __filled == 0) {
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

# A whole number with a comma between each group of three digits:
# 1250 -> "1,250".
function grouped(number, __digits, __groups) {
  __digits = (number + 0) ""
  __groups = ""
  while (length(__digits) > 3) {
    __groups = "," substr(__digits, length(__digits) - 2) __groups
    __digits = substr(__digits, 1, length(__digits) - 3)
  }
  return __digits __groups
}

# Lines added as the changes column shows them: 1250 -> "+1,250".
function added_of(lines) {
  return "+" grouped(lines)
}

# Lines removed as the changes column shows them: 45 -> "-45".
function removed_of(lines) {
  return "-" grouped(lines)
}

# Lines added and lines removed as the changes column shows them, each
# right-aligned in its part of the column: 4 and 0 under a total of 17 and
# 4 -> " +4  -0".
function changes_of(added, removed) {
  return sprintf("%" ADDED_WIDTH "s", added_of(added)) CHANGES_GAP sprintf("%" REMOVED_WIDTH "s", removed_of(removed))
}

# The changes of a node.
function node_changes(node) {
  return changes_of(ADDED[node], REMOVED[node])
}

# The changes of every changed file together.
function total_changes() {
  return changes_of(ADDED_TOTAL, REMOVED_TOTAL)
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

# The width of the lines added in the changes column. No row has more
# lines added than the totals row, so the total is the longest.
function added_width() {
  return length(added_of(ADDED_TOTAL))
}

# The width of the lines removed in the changes column, which the total is
# the longest of in the same way.
function removed_width() {
  return length(removed_of(REMOVED_TOTAL))
}

# The width of the changes column: the longer of its header and the total,
# which no row is longer than.
function changes_width() {
  return longer(length(HEADER_CHANGES), length(total_changes()))
}

# One row of the table: the area, then the count and the changes, each
# right-aligned in its column, then the heatmap. The area takes the number
# of columns given.
function row_of(area, columns, count, changes, heatmap) {
  return padded(area, columns, AREA_WIDTH) GAP \
    sprintf("%" COUNT_WIDTH "s", count) GAP \
    sprintf("%" CHANGES_WIDTH "s", changes) GAP \
    heatmap
}

# The row of a node.
function node_row(node) {
  return row_of(label_of(node), label_width(node), COUNT[node], node_changes(node), bar_of(node_lines(node)))
}

# A row whose first cell is plain text: the header or the totals.
function plain_row(text, count, changes, heatmap) {
  return row_of(text, length(text), count, changes, heatmap)
}

# A rule as wide as the table.
function rule() {
  return repeated(RULE, AREA_WIDTH + COUNT_WIDTH + CHANGES_WIDTH + BAR_WIDTH + 3 * length(GAP))
}

# Prints the totals row between two rules: every review, every changed
# file, and the bar of all the changed lines.
function print_total() {
  print rule()
  print plain_row(TOTAL, REVIEWS, total_changes(), bar_of(total_lines()))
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
  ADDED_WIDTH = added_width()
  REMOVED_WIDTH = removed_width()
  CHANGES_WIDTH = changes_width()

  print plain_row(HEADER_AREA, count_header(), HEADER_CHANGES, HEADER_HEATMAP)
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
  CHANGES_GAP = "  "
  RULE = "-"
  REVIEW = "review"
  CHANGE = "change"
  HEADER_AREA = "Area"
  HEADER_CHANGES = "Changes"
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
