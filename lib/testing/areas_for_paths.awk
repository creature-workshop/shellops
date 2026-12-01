# Prints the areas that changed files belong to, as a list of names in
# byte order, each once. Loaded after testing.awk, whose areas_for_file
# says which areas a file belongs to.
#
# Input: the areas, and ahead of them, with --with, the changed files.

function main(line) {
  tree_line(line)
}

# Adds the areas of one file to NAMES.
function add_areas_of(file, __names, __count, __i) {
  __count = areas_for_file(ROOT, file, __names)
  for (__i = 1; __i <= __count; __i++) {
    NAMES[++COUNT] = __names[__i]
  }
}

BEGIN {
  CHANGED = tree_ahead()
  ROOT = tree_open()
  COUNT = 0
}

END {
  if (REFUSED) {
    exit 1
  }

  for (file = NODE_FIRST[CHANGED]; file != 0; file = NODE_NEXT[file]) {
    add_areas_of(text_of(file))
  }

  COUNT = unique_texts(NAMES, COUNT)
  if (COUNT == 0) {
    print "0.:list"
  }
  print_texts(NAMES, COUNT, -1)
}

{ main($0) }
