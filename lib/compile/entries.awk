# Prints the index entry of each source the compile reads, once, as it is
# listed. Reads index entries that each follow a letter, and keeps the ones
# under H, which every entry has; an entry listed again under C or R, for a
# file that differs or is gone, is not printed a second time. Loaded after
# source_paths.awk.
#
#   H 100644 3f1c... 0	lib/greet.sh
#   C 100644 3f1c... 0	lib/greet.sh
#   H 100644 77aa... 0	lib/data.json
#     ->  H 100644 3f1c... 0	lib/greet.sh
function main(line) {
  if (line ~ /^H / && compiles(path_of(line))) {
    print line
  }
}

{ main($0) }
