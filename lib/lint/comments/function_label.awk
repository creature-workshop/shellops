# Flags a function doc whose label does not say what the function is to its
# callers, a PUB_FUN or FUN label on a block that documents no function, and a
# label that disagrees with the name. Loaded with the scanner runtime and the
# doc-block library:
#   awk -v root=<repository root> -f scan.awk -f doc_block.awk -f function_label.awk
#
# A function doc is a doc block whose first follower defines a function, a
# follower being the next line that is neither blank nor a whole-line `#`
# comment: a shellcheck directive between the doc and the function is
# addressed to a tool and does not part them (ADR 000035). It opens on PUB_FUN when the function is a library module's public
# surface: defined under lib/ or interpreter/, named without the leading `__`
# that ADR 000031 gives a private function, and not a plugin's `@` role, whose
# reach is the kind's to say. A role is an `@` name indented inside the
# plugin's outer function; an `@` name at column zero is a structs verb, and
# public. Every other function doc opens on FUN: a private
# function, a role, and any function of an entrypoint, which is run rather than
# imported (ADR 000034), or of a template one is written from. A plugin's outer
# `@<kind>.<name>()` defines no function of its own to the scanner, so the doc
# above it is the plugin's and keeps its label. The lowering keys on the label
# to place the doc and to read the function's visibility, so the label and the
# name have to agree.
#
# Emits "<name>:<lineno>: <message>". Vars: -v root=<dir> keys the files under
# the repository root; -v fname=<display name> (default FILENAME).

# The file's key: its path under the repository root, or from its last lib/ or
# interpreter/ component when it sits elsewhere, so a fixture is still a
# library file. A path with neither keys to nothing.
function file_key(path, __rest, __found) {
  if (root != "" && index(path, root "/") == 1) {
    return substr(path, length(root) + 2)
  }
  if (path ~ /^(lib|interpreter)\//) {
    return path
  }
  __rest = path
  __found = ""
  while (match(__rest, /\/(lib|interpreter)\//)) {
    __found = substr(__rest, RSTART + 1)
    __rest = substr(__rest, RSTART + 1)
  }
  return __found
}

# True when KEY is a library file: under lib/ or interpreter/, and not a
# template for an entrypoint, whose functions are an entrypoint's.
function is_library(key) {
  return (key ~ /^(lib|interpreter)\// && key !~ /\.template\.sh$/)
}

# True when LINE is a whole-line `#` comment.
function is_comment(line) {
  return (line ~ /^[ \t]*#/)
}

# True when TERM is one of the two labels a function doc opens on.
function is_function_label(term) {
  return (term == "PUB_FUN" || term == "FUN")
}

# The name a function-definition LINE defines: `git__tracked_files` from
# `git__tracked_files() {`, `@run` from `  @run() {`.
function defined_name(line, __name) {
  __name = line
  sub(/^[ \t]*function[ \t]+/, "", __name)
  sub(/^[ \t]*/, "", __name)
  sub(/[ \t]*\(.*$/, "", __name)
  return __name
}

# True when the function-definition LINE defines a plugin's role: an `@` name
# indented inside the plugin's outer function. An `@` name at column zero is
# a verb of the structs API, public like any library function.
function is_role_def(line) {
  return (line ~ /^[ \t]+(function[ \t]+)?@/)
}

# The label the doc of the function NAME, defined on LINE, opens on: PUB_FUN
# for a library function that is neither private nor a role, FUN otherwise.
function expected_label(name, line) {
  if (!library) {
    return "FUN"
  }
  if (name ~ /^__/ || is_role_def(line)) {
    return "FUN"
  }
  return "PUB_FUN"
}

# Judges the doc block that just closed, given its first non-blank follower
# (empty at end of file). One that sits on a function is judged against the
# function's name; any other may carry any label but a function doc's.
function settle_block(follower, __name, __want) {
  awaiting = 0
  if (!is_func_def(follower)) {
    if (is_function_label(pending_term)) {
      note(pending_at, pending_term " names a function doc; this block sits on no function")
    }
    return
  }
  __name = defined_name(follower)
  __want = expected_label(__name, follower)
  if (pending_term == __want) {
    return
  }
  if (is_function_label(pending_term)) {
    note(pending_at, pending_term " above " __name ", which is " reach_of(__name, follower) "; open on " __want)
    return
  }
  note(pending_at, "function doc opens on " pending_term "; " __name " is " reach_of(__name, follower) ", so it opens on " __want)
}

# What the function NAME, defined on LINE, is to its callers, for the
# finding's prose.
function reach_of(name, line) {
  if (!library) {
    return "an entrypoint's function"
  }
  if (is_role_def(line)) {
    return "a plugin's role"
  }
  if (name ~ /^__/) {
    return "private to its module"
  }
  return "public"
}

# Resets to the state a fresh file starts in.
function begin_file() {
  library = is_library(file_key(FILENAME))
  awaiting = 0
  in_heredoc = 0
  in_doc = 0
}

FNR == 1 {
  begin_file()
}

{
  if (in_heredoc) {
    if (closes_heredoc($0)) {
      in_heredoc = 0
      if (in_doc) {
        in_doc = 0
        awaiting = 1
      }
    }
    next
  }

  if (awaiting && !is_blank($0) && !is_comment($0)) {
    settle_block($0)
  }

  if (opens_heredoc($0)) {
    in_heredoc = 1
    if (is_doc_opener($0)) {
      in_doc = 1
      pending_at = FNR
      pending_term = term
    }
  }
}

END {
  if (awaiting) {
    settle_block("")
  }
}
