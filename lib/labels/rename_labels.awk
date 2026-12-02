# Finds the renames in a label diff, and prints the diff with them:
# {create, update, archive, rename}.
#
# Input: a label diff, {create, update, archive}, and ahead of it, with
#        --with, the renames, a map of an old name to its new name.
# Output: a label to archive under an old name and a label to create under
#         its new name are one rename, {id, from, name, color, description}:
#         the forge's id and the old name, then the new label. Neither is
#         in archive or create. Every other label stays where it is.
#
#   {"create":[{"name":"release/stable","color":"#555566","description":"D"}],
#    "update":[],"archive":[{"id":7,"name":"meta/release"}]}
#   with {"meta/release":"release/stable"}
#   -> {"create":[],"update":[],"archive":[],
#       "rename":[{"id":7,"from":"meta/release","name":"release/stable","color":"#555566","description":"D"}]}

function main(line) {
  tree_line(line)
}

# Notes each label to create and each label to archive under its name.
function note_changes(__label) {
  for (__label = NODE_FIRST[member(DIFF, "create")]; __label != 0; __label = NODE_NEXT[__label]) {
    CREATED[text_of(member(__label, "name"))] = __label
  }
  for (__label = NODE_FIRST[member(DIFF, "archive")]; __label != 0; __label = NODE_NEXT[__label]) {
    ARCHIVED[text_of(member(__label, "name"))] = __label
  }
}

# Notes each rename whose old name is to be archived and whose new name is
# to be created.
function pair_renames(__rename, __old, __new) {
  for (__rename = NODE_FIRST[RENAMES]; __rename != 0; __rename = NODE_NEXT[__rename]) {
    __old = name_of(__rename)
    __new = text_of(__rename)
    if ((__old in ARCHIVED) && (__new in CREATED)) {
      PAIRED_OLD[++PAIRS] = __old
      NEW_OF[__old] = __new
      IS_RENAMED[__old] = 1
      IS_RENAMED[__new] = 1
    }
  }
}

# Prints a list of the diff under its name, without the labels that are
# part of a rename.
function print_unpaired(list, __label, __count) {
  print_open(0, wrap(list), "list")

  __count = 0
  for (__label = NODE_FIRST[member(DIFF, list)]; __label != 0; __label = NODE_NEXT[__label]) {
    if (!(text_of(member(__label, "name")) in IS_RENAMED)) {
      print_node(__label, 1, __count++)
    }
  }
}

# Prints the renames, each {id, from, name, color, description}.
function print_renames(__i, __old, __created) {
  print_open(0, wrap("rename"), "list")

  for (__i = 1; __i <= PAIRS; __i++) {
    __old = PAIRED_OLD[__i]
    __created = CREATED[NEW_OF[__old]]
    print_open(1, __i - 1, "map")
    print_node(member(ARCHIVED[__old], "id"), 2, wrap("id"))
    print_str(2, "from", __old)
    print_node(member(__created, "name"), 2, wrap("name"))
    print_node(member(__created, "color"), 2, wrap("color"))
    print_node(member(__created, "description"), 2, wrap("description"))
  }
}

BEGIN {
  RENAMES = tree_ahead()
  DIFF = tree_open()
  PAIRS = 0
}

END {
  if (REFUSED) {
    exit 1
  }

  note_changes()
  pair_renames()
  print_unpaired("create")
  print_node(member(DIFF, "update"), 0, wrap("update"))
  print_unpaired("archive")
  print_renames()
}

{ main($0) }
