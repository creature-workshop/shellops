# Prints the path of each source the compile reads whose file differs from
# its index entry and is still there, one per line, in the listing's order.
# Reads index entries that each follow a letter: C for an entry whose file
# differs or is gone, R for one whose file is gone, H for every entry.
# Loaded after source_paths.awk.
#
#   H 100644 3f1c... 0	lib/greet.sh
#   C 100644 3f1c... 0	lib/greet.sh
#   H 100644 9a02... 0	lib/gone.sh
#   R 100644 9a02... 0	lib/gone.sh
#   C 100644 9a02... 0	lib/gone.sh
#     ->  lib/greet.sh
function main(line, __path) {
  __path = path_of(line)
  if (!compiles(__path)) {
    return
  }
  if (line ~ /^R /) {
    gone[__path] = 1
  } else if (line ~ /^C /) {
    differing[++differing_count] = __path
  }
}

# Prints each differing path whose file is still there.
function print_edited(__i) {
  for (__i = 1; __i <= differing_count; __i++) {
    if (!(differing[__i] in gone)) {
      print differing[__i]
    }
  }
}

{ main($0) }

END { print_edited() }
