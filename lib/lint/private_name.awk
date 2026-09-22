# A private name in a library file begins with that file's module path.
# Loaded with the scanner runtime:
#
#   awk -v root=<repository root> -f scan.awk -f private_name.awk
#
# The module path is the directories under lib/ or interpreter/, joined by
# __. A file sitting in one of those two roots takes its path from its own
# name. A plugin role's bindings stay __<plugin>_<role>__, the prefix the
# interpreter re-homes the role to, and a line carrying
# `# private-name-check: allow` is left alone. A name inside a comment or a
# heredoc is not read.
#
# Output: "<name>:<lineno>: <message>". Vars: -v root=<dir> keys a file
# under the repository root; -v fname=<display name> (default FILENAME).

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

# Records the plugin LINE defines, so a role inside it is known by that
# plugin. Returns 1 when LINE is an outer @<kind>.<name>().
function remember_plugin(line, __name) {
  if (line !~ /^[ \t]*@[A-Za-z0-9_]+\.[A-Za-z0-9_-]+[ \t]*\(\)/) {
    return 0
  }
  __name = line
  sub(/^[ \t]*@[A-Za-z0-9_]+\./, "", __name)
  sub(/[ \t]*\(\).*/, "", __name)
  gsub(/-/, "_", __name)
  plugin = __name
  return 1
}

# Records the role LINE defines, under the plugin already seen. Returns 1
# when LINE is an indented @<role>().
function remember_role(line, __role) {
  if (plugin == "") {
    return 0
  }
  if (line !~ /^[ \t]+@[A-Za-z0-9_]+[ \t]*\(\)/) {
    return 0
  }
  __role = line
  sub(/^[ \t]*@/, "", __role)
  sub(/[ \t]*\(\).*/, "", __role)
  role_count++
  role_prefix[role_count] = "__" plugin "_" __role "__"
  return 1
}

# True when NAME begins with this file's module prefix or a role prefix
# recorded in it.
function name_belongs(name, __i) {
  if (prefix != "" && index(name, prefix) == 1) {
    return 1
  }
  for (__i = 1; __i <= role_count; __i++) {
    if (index(name, role_prefix[__i]) == 1) {
      return 1
    }
  }
  return 0
}

# Reports every private name on LINE that this file's module does not own.
function judge_line(line, __rest, __name) {
  if (prefix == "") {
    return
  }
  if (is_comment(line)) {
    return
  }
  if (line ~ /private-name-check:[ \t]*allow/) {
    return
  }
  __rest = line
  while (match(__rest, /(^|[^A-Za-z0-9_])__[A-Za-z][A-Za-z0-9_]*/)) {
    __name = substr(__rest, RSTART, RLENGTH)
    sub(/^[^_]/, "", __name)
    if (!name_belongs(__name)) {
      note(FNR, "private name " __name " does not begin with " prefix)
    }
    __rest = substr(__rest, RSTART + RLENGTH)
  }
}

# Resets to the state a fresh file starts in.
function begin_file() {
  role_count = 0
  plugin = ""
  in_heredoc = 0
  prefix = module_prefix(library_key(FILENAME))
}

# Reads one line inside a heredoc: the closer ends it.
function read_heredoc(line) {
  if (closes_heredoc(line)) {
    in_heredoc = 0
  }
}

# Reads one line of code: a plugin and a role are recorded before the line
# is judged, so a role's bindings on the lines below are already known.
function read_line(line) {
  remember_plugin(line)
  remember_role(line)
  judge_line(line)
  if (opens_heredoc(line)) {
    in_heredoc = 1
  }
}

FNR == 1 {
  begin_file()
}

{
  if (in_heredoc) {
    read_heredoc($0)
  } else {
    read_line($0)
  }
}
