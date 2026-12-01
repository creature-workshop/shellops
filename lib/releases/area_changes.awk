# Prints one line for each changed file of a release: the word change, the
# lines added to the file, the lines removed from it, and the names of the
# areas the file belongs to, with a space between them. area_tree.awk reads
# these lines. Loaded after lib/testing/testing.awk, whose areas_for_file
# says which areas a file belongs to.
#
# Input: the areas, and ahead of them, with --with, the changed files as a
# list of lines, each "<added>TAB<removed>TAB<path>". A binary file has -
# for both numbers, and counts as no lines.
#
#   12<TAB>3<TAB>lib/forge/api.sh  ->  change 12 3 lib.forge
#   1<TAB>1<TAB>README.md          ->  change 1 1

function main(line) {
  tree_line(line)
}

# The line for one changed file.
function change_line(changed, __fields, __names, __count, __i, __line) {
  split(changed, __fields, "\t")
  __line = "change " (__fields[1] + 0) " " (__fields[2] + 0)

  __count = areas_for_file(ROOT, __fields[3], __names)
  for (__i = 1; __i <= __count; __i++) {
    __line = __line " " __names[__i]
  }
  return __line
}

# Prints the line of every changed file, as a list.
function print_change_lines(__file, __lines, __count) {
  __count = 0
  for (__file = NODE_FIRST[CHANGED]; __file != 0; __file = NODE_NEXT[__file]) {
    __lines[++__count] = change_line(text_of(__file))
  }

  if (__count == 0) {
    print "0.:list"
  }
  print_texts(__lines, __count, -1)
}

BEGIN {
  CHANGED = tree_ahead()
  ROOT = tree_open()
}

END {
  if (REFUSED) {
    exit 1
  }

  print_change_lines()
}

{ main($0) }
