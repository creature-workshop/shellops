# The module path a library file's names begin with. Loaded ahead of a check
# that judges names:
#
#   awk -v root=<repository root> -f scan.awk -f name_prefix.awk -f <check>.awk
#
# The path is the directories under lib/ or interpreter/, joined by __. A
# file sitting in one of those two roots takes its path from its own name.
# A private name begins with __ and then that path; a public name begins
# with the path alone.

# The path under lib/ or interpreter/ that PATH is, wherever a fixture has
# nested it. A file outside both is nothing.
function library_key(path, __stripped, __rest, __found) {
  __stripped = path
  if (root != "" && index(path, root "/") == 1) {
    __stripped = substr(path, length(root) + 2)
  }
  if (__stripped ~ /^(lib|interpreter)\//) {
    return __stripped
  }
  __rest = __stripped
  __found = ""
  while (match(__rest, /\/(lib|interpreter)\//)) {
    __found = substr(__rest, RSTART + 1)
    __rest = substr(__rest, RSTART + 1)
  }
  return __found
}

# The private-name prefix KEY's module binds under, or nothing when KEY is
# not a library file. A template for an entrypoint is not a library file.
function module_prefix(key, __rest, __dir, __base) {
  if (key !~ /^(lib|interpreter)\/.*\.sh$/) {
    return ""
  }
  if (key ~ /\.template\.sh$/) {
    return ""
  }
  __rest = key
  sub(/^(lib|interpreter)\//, "", __rest)
  if (__rest !~ /\//) {
    __base = __rest
    sub(/\.(api|func|op)\.sh$/, "", __base)
    sub(/\.sh$/, "", __base)
    gsub(/-/, "_", __base)
    return "__" __base "__"
  }
  __dir = __rest
  sub(/\/[^\/]+$/, "", __dir)
  gsub(/-/, "_", __dir)
  gsub(/\//, "__", __dir)
  return "__" __dir "__"
}

# The public-name prefix KEY's module binds under: the private prefix with
# its leading __ dropped, or nothing when the file has no module path.
function public_prefix(key, __private) {
  __private = module_prefix(key)
  if (__private == "") {
    return ""
  }
  return substr(__private, 3)
}
