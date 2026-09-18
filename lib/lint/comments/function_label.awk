# Flags a function doc whose label does not say what the function is to its
# callers, a PUB_FUN or FUN label on a block that documents no function, and a
# label that disagrees with the name. Loaded with the scanner runtime and the
# doc-block library:
#   awk -v root=<repository root> -f scan.awk -f doc_block.awk -f function_label.awk
#
# A function doc is a doc block whose closer is immediately followed by a
# function definition: a whole-line `#` comment between them, a shellcheck
# directive, is addressed to a tool and does not part them (ADR 000035), but
# a blank line does, and the block above it documents no function. It opens
# on PUB_FUN when the function is a library module's public surface: defined
# under lib/ or interpreter/, named without the leading `__` that ADR 000031
# gives a private function, and not a plugin's `@` role, whose reach is the
# kind's to say. A role is an `@` name indented inside the plugin's outer
# function; an `@` name at column zero is a structs verb, and public. Every
# other function doc opens on FUN: a private function, a role, and any
# function of an entrypoint, which is run rather than imported (ADR 000034),
# or of a template one is written from. A plugin's outer `@<kind>.<name>()`
# defines no function of its own to the scanner, so the doc above it is the
# plugin's and keeps its label. The lowering keys on the label to place the
# doc and to read the function's visibility, so the label and the name have
# to agree.
#
# Emits "<name>:<lineno>: <message>", <lineno> being FNR, awk's count of
# lines read from the current file. Vars: -v root=<dir> keys the files under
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

# True when KEY is a library file: a .sh under lib/ or interpreter/, and not
# a template for an entrypoint, whose functions are an entrypoint's.
function is_library(key) {
  return (key ~ /^(lib|interpreter)\/.*\.sh$/ && key !~ /\.template\.sh$/)
}

# True when TERM is one of the two labels a function doc opens on.
function is_function_label(term) {
  return (term == "PUB_FUN" || term == "FUN")
}

# True when LINE is a whole-line `#` comment.
function is_comment(line) {
  return (line ~ /^[ \t]*#/)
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
# indented inside the plugin's outer function.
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

# Judges the doc block that just closed against its follower LINE, the line
# right after its closer (empty at end of file). One followed by a function
# is judged against the function's name; any other may carry any label but a
# function doc's.
function settle_block(line, __name, __want) {
  awaiting = 0
  if (!is_func_def(line)) {
    if (is_function_label(pending_term)) {
      note(pending_at, pending_term " names a function doc; this block is not followed by a function")
    }
    return
  }
  __name = defined_name(line)
  __want = expected_label(__name, line)
  if (pending_term == __want) {
    return
  }
  if (is_function_label(pending_term)) {
    note(pending_at, pending_term " above " __name ", which is " reach_of(__name, line) "; open on " __want)
    return
  }
  note(pending_at, "function doc opens on " pending_term "; " __name " is " reach_of(__name, line) ", so it opens on " __want)
}

# Reads one line inside a heredoc: the closer ends it, and a doc block's
# closer hands the block to the line that follows.
function read_heredoc_line(line) {
  if (!closes_heredoc(line)) {
    return
  }
  in_heredoc = 0
  if (in_doc) {
    in_doc = 0
    awaiting = 1
  }
}

# Reads one line of code: settles the doc block that just closed against it,
# unless it is a comment addressed to a tool, and opens the heredoc it starts.
function read_code_line(line) {
  if (awaiting && !is_comment(line)) {
    settle_block(line)
  }
  if (opens_heredoc(line)) {
    in_heredoc = 1
    if (is_doc_opener(line)) {
      in_doc = 1
      pending_at = FNR
      pending_term = term
    }
  }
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
    read_heredoc_line($0)
  } else {
    read_code_line($0)
  }
}

END {
  if (awaiting) {
    settle_block("")
  }
}
