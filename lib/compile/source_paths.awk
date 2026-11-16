# What the programs beside this file share: which path a line of a listing
# names, and whether the compile reads that path. A line is a path, or an
# index entry whose path follows its tab. Loaded before the program, with
# its own -f.

# The path LINE names: what follows its tab, or the whole line without one.
function path_of(line, __tab) {
  __tab = index(line, "\t")
  if (__tab) {
    return substr(line, __tab + 1)
  }
  return line
}

# True when the compile reads PATH: a library module, lib/**/*.sh that is no
# plugin, or a type plugin, lib/**/*.type.op.sh.
function compiles(path) {
  if (path ~ /^lib\/.*\.type\.op\.sh$/) {
    return 1
  }
  return path ~ /^lib\/.*\.sh$/ && path !~ /\.op\.sh$/
}
