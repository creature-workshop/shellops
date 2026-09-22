# A private name in a library file begins with its owner's path: a function
# or a constant with the module's, a function's variable with the function's.
# Loaded with the scanner runtime, the prefix library and the scope library:
#
#   awk -v root=<repository root> -f scan.awk -f name_prefix.awk -f scope.awk -f private_name.awk
#
# The module path is the directories under lib/ or interpreter/, joined by
# __. A file sitting in one of those two roots takes its path from its own
# name; api.sh is the module itself, so api is never a segment. A variable
# assigned inside a function begins with __<function>__, the function's name
# with its own leading __ folded in, and a plugin's inner @<role> is the
# function <plugin>_<role>. A variable read inside a function may also be the
# module's: a constant, or a sibling's out-parameter. A @let line is the
# let-pairing check's. A line carrying `# private-name-check: allow` is left
# alone. A name inside a comment or a heredoc is not read.
#
# Output: "<name>:<lineno>: <message>". Vars: -v root=<dir> keys a file
# under the repository root; -v fname=<display name> (default FILENAME).

# True when LINE carries the marker that exempts it.
function is_allowed(line) {
  return line ~ /private-name-check:[ \t]*allow/
}

# True when LINE is a @let or @unlet, whose prefix the let-pairing check reads.
function is_binding(line) {
  return line ~ /^[ \t]*@(let|unlet)([ \t]|$)/
}

# True when the text BEFORE a name ends on the $ or ${ that reads it.
function is_read(before) {
  return before ~ /[${]$/
}

# True when a name with the text BEFORE it and the two characters AFTER it is
# being assigned: `name=`, `name+=`, or the word of a for, read, mapfile,
# local, declare, export, readonly or unset.
function is_assignment(before, after) {
  if (after ~ /^\+?=/) {
    return 1
  }
  return before ~ /(^|[ \t;|&(])(for|local|declare|typeset|export|readonly|unset|read|mapfile|readarray)([ \t]+-[A-Za-z]+)*[ \t]+$/
}

# True when NAME spells api, the module's own file, as the segment after the
# module path.
function names_api(name) {
  return substr(name, length(prefix) + 1) ~ /^api(__|$)/
}

# Reports the function or constant NAME unless the module owns it.
function judge_function(name) {
  if (index(name, prefix) != 1) {
    note(FNR, "private name " name " does not begin with " prefix)
    return
  }
  if (names_api(name)) {
    note(FNR, "private name " name " spells api, the module's own file, as a segment")
  }
}

# Reports the variable NAME assigned in the function FN unless it begins with
# the function's prefix. At the root a variable is the module's constant.
function judge_assignment(name, fn, __own) {
  if (fn == "") {
    judge_function(name)
    return
  }
  __own = scope_local_prefix(fn)
  if (index(name, __own) == 1) {
    return
  }
  if (foreign_variable[scope_depth] == "") {
    foreign_variable[scope_depth] = name
  }
  assigned_here[name] = 1
  note(FNR, "variable " name " is assigned in " fn ", whose variables begin with " __own)
}

# Reports the variable NAME read in the function FN unless the function or
# the module owns it. A variable already reported where it was assigned is
# not reported again at each read.
function judge_read(name, fn) {
  if (fn != "" && index(name, scope_local_prefix(fn)) == 1) {
    return
  }
  if (index(name, prefix) == 1 || (name in assigned_here)) {
    return
  }
  if (fn == "") {
    note(FNR, "private name " name " does not begin with " prefix)
    return
  }
  note(FNR, "private name " name " is read in " fn " and is neither its variable nor the module's")
}

# Judges one NAME by how the line uses it: read, assigned, or named as a
# function.
function judge_name(name, before, after, __fn) {
  __fn = scope_function()
  if (is_read(before)) {
    judge_read(name, __fn)
  } else if (is_assignment(before, after)) {
    judge_assignment(name, __fn)
  } else {
    judge_function(name)
  }
}

# Reports every private name on LINE that its owner does not own.
function judge_line(line, __rest, __match, __name, __before, __end) {
  if (prefix == "" || is_comment(line) || is_allowed(line) || is_binding(line)) {
    return
  }
  __rest = line
  while (match(__rest, /(^|[^A-Za-z0-9_])__[A-Za-z][A-Za-z0-9_]*/)) {
    __match = substr(__rest, RSTART, RLENGTH)
    __end = RSTART + RLENGTH
    if (__match ~ /^_/) {
      __name = __match
      __before = ""
    } else {
      __name = substr(__match, 2)
      __before = substr(__rest, 1, RSTART)
    }
    judge_name(__name, __before, substr(__rest, __end, 2))
    __rest = substr(__rest, __end)
  }
}

# Reports, at the definition, a function whose variables were assigned under
# another prefix, so a renamed function carries its variables with it.
function close_function(__fn) {
  __fn = scope_function()
  if (foreign_variable[scope_depth] == "") {
    return
  }
  note(scope_opened_at(), "the variables of " __fn " begin with " scope_local_prefix(__fn) "; " foreign_variable[scope_depth] " does not")
}

# Resets to the state a fresh file starts in.
function begin_file() {
  in_heredoc = 0
  split("", assigned_here)
  scope_begin_file()
  prefix = module_prefix(library_key(FILENAME))
}

# Reads one line inside a heredoc: the closer ends it.
function read_heredoc(line) {
  if (closes_heredoc(line)) {
    in_heredoc = 0
  }
}

# Reads one line of code: a closing function is judged as a whole before the
# scope moves, and a line is judged inside the function it sits in.
function read_line(line) {
  if (scope_closes(line)) {
    close_function()
  }
  scope_read(line)
  if (scope_opens(line)) {
    foreign_variable[scope_depth] = ""
    split("", assigned_here)
  }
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
