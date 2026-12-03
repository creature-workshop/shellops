# Merges a repository's release notes config over the default one, and
# prints the result: {groups: [{header, labels}], skip, default_group}.
#
# Input: the default config, and ahead of it, with --with, the
#        repository's config.
# Output: the default groups, changed by each of the repository's groups in
#         turn. A label the repository's group lists leaves the group that
#         had it. A group with a header the config already has gets the
#         labels added to it. A group with a new header goes in front of the
#         group it took its first label from, and at the end when it took
#         none. A group left with no label is dropped. The repository's skip
#         labels are added to the default ones, and its default_group is
#         used when it gives one.
#
#   {"groups":[{"header":"Features","labels":["type/feature"]},
#              {"header":"Fixes","labels":["type/fix"]},
#              {"header":"Chores","labels":["type/chore"]}],
#    "skip":["release/stable"],"default_group":"Other"}
#   with {"groups":[{"header":"Development","labels":["type/feature","type/fix"]},
#                   {"header":"Client work","labels":["client/acme"]}]}
#   -> {"groups":[{"header":"Development","labels":["type/feature","type/fix"]},
#                 {"header":"Chores","labels":["type/chore"]},
#                 {"header":"Client work","labels":["client/acme"]}],
#       "skip":["release/stable"],"default_group":"Other"}

function main(line) {
  tree_line(line)
}

# Notes each default group, in order, with its labels.
function note_default_groups(__group) {
  for (__group = NODE_FIRST[member(DEFAULTS, "groups")]; __group != 0; __group = NODE_NEXT[__group]) {
    GROUPS++
    HEADER[GROUPS] = text_of(member(__group, "header"))
    GROUP_OF[HEADER[GROUPS]] = GROUPS
    PLACE[GROUPS] = GROUPS * PLACE_STEP
    take_labels(GROUPS, __group)
  }
}

# Applies each of the repository's groups, in order.
function apply_own_groups(__group, __header) {
  for (__group = NODE_FIRST[member(OWN, "groups")]; __group != 0; __group = NODE_NEXT[__group]) {
    __header = text_of(member(__group, "header"))
    if (!(__header in GROUP_OF)) {
      add_group(__header, __group)
    }
    take_labels(GROUP_OF[__header], __group)
  }
}

# Adds a group with a new header: in front of the group that has the first
# of its labels that any group has, and at the end when no group has one.
function add_group(header, group, __label, __owner) {
  GROUPS++
  ADDED++
  HEADER[GROUPS] = header
  GROUP_OF[header] = GROUPS
  PLACE[GROUPS] = (GROUPS + 1) * PLACE_STEP + ADDED

  for (__label = NODE_FIRST[member(group, "labels")]; __label != 0; __label = NODE_NEXT[__label]) {
    __owner = OWNER[text_of(__label)]
    if (__owner != "") {
      PLACE[GROUPS] = PLACE[__owner] - PLACE_STEP / 2 + ADDED
      return
    }
  }
}

# Gives each label of a config's group to the group numbered number, and
# takes it from the group that had it.
function take_labels(number, group, __label, __name) {
  for (__label = NODE_FIRST[member(group, "labels")]; __label != 0; __label = NODE_NEXT[__label]) {
    __name = text_of(__label)
    if (OWNER[__name] == number) {
      continue
    }
    if (OWNER[__name] != "") {
      LABELS[OWNER[__name]]--
    }
    OWNER[__name] = number
    LABELS[number]++
    LABEL[number, ++LISTED[number]] = __name
  }
}

# Orders the groups that still have a label by their place.
function order_groups(__i, __j, __held) {
  for (__i = 1; __i <= GROUPS; __i++) {
    if (LABELS[__i] > 0) {
      ORDERED[++KEPT] = __i
    }
  }
  for (__i = 2; __i <= KEPT; __i++) {
    __held = ORDERED[__i]
    for (__j = __i - 1; __j >= 1 && PLACE[ORDERED[__j]] > PLACE[__held]; __j--) {
      ORDERED[__j + 1] = ORDERED[__j]
    }
    ORDERED[__j + 1] = __held
  }
}

# Prints the groups in order, each {header, labels}.
function print_groups(__i) {
  print_open(0, wrap("groups"), "list")

  for (__i = 1; __i <= KEPT; __i++) {
    print_open(1, __i - 1, "map")
    print_str(2, "header", HEADER[ORDERED[__i]])
    print_labels(ORDERED[__i])
  }
}

# Prints the labels a group still has, in the order it got them.
function print_labels(number, __i, __count) {
  print_open(2, wrap("labels"), "list")

  __count = 0
  for (__i = 1; __i <= LISTED[number]; __i++) {
    if (OWNER[LABEL[number, __i]] == number) {
      print_item(3, __count++, LABEL[number, __i])
    }
  }
}

# Prints the default skip labels, then the repository's that are not among
# them.
function print_skip(__count) {
  print_open(0, wrap("skip"), "list")

  __count = print_new_items(member(DEFAULTS, "skip"), 0)
  print_new_items(member(OWN, "skip"), __count)
}

# Prints each text of a list that has not been printed, numbered from
# count, and returns the next number.
function print_new_items(list, count, __item, __text) {
  for (__item = NODE_FIRST[list]; __item != 0; __item = NODE_NEXT[__item]) {
    __text = text_of(__item)
    if (!(__text in SKIPPED)) {
      SKIPPED[__text] = 1
      print_item(1, count++, __text)
    }
  }
  return count
}

# Prints a str line that is an element of a list.
function print_item(depth, position, text) {
  print depth "." position ":str=" wrap(text)
}

# Prints the repository's default group, and the default one when the
# repository gives none.
function print_default_group(__own) {
  __own = text_or(member(OWN, "default_group"), "")
  if (__own != "") {
    print_str(0, "default_group", __own)
  } else {
    print_str(0, "default_group", text_of(member(DEFAULTS, "default_group")))
  }
}

BEGIN {
  OWN = tree_ahead()
  DEFAULTS = tree_open()
  PLACE_STEP = 1000
  GROUPS = 0
  ADDED = 0
  KEPT = 0
}

END {
  if (REFUSED) {
    exit 1
  }

  note_default_groups()
  apply_own_groups()
  order_groups()
  print_groups()
  print_skip()
  print_default_group()
}

{ main($0) }
