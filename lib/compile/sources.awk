# Prints the path of each line that names a source the compile reads. A
# line is a path, or an index entry whose path follows its tab. Loaded
# after source_paths.awk.
function main(line, __path) {
  __path = path_of(line)
  if (compiles(__path)) {
    print __path
  }
}

{ main($0) }
