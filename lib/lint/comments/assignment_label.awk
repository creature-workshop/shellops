# Flags a doc block above a module-root variable or constant whose label does
# not say what the name is, a VAR, CONST, PUB_VAR or PUB_CONST label on a block
# that documents no assignment, and a label that disagrees with the name.
# Loaded with the scanner runtime and the doc-block library:
#   awk -v root=<repository root> -f scan.awk -f doc_block.awk -f assignment_label.awk
#
# An assignment doc is a doc block whose follower, the next line that is
# neither blank nor a whole-line `#` comment, assigns a name at the root of
# the file (`name=`, `readonly name=`, `export name=`) or declares an enum
# (`@enum name ...`), and that is not the file's own doc, which the file-label
# check judges whatever follows it. The name says which label: a constant is a name whose
# last `__` segment is upper case (ADR 000031), and takes CONST; any other
# takes VAR. The PUB_ prefix goes on a library file's name that has no
# leading `__`, the one public constant being an enum's (ADR 000031); an
# entrypoint's names take no prefix, as its functions do (ADR 000034).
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
# template for an entrypoint.
function is_library(key) {
  return (key ~ /^(lib|interpreter)\// && key !~ /\.template\.sh$/)
}

# True when TERM is one of the four labels an assignment doc opens on.
function is_assignment_label(term) {
  return (term == "VAR" || term == "CONST" || term == "PUB_VAR" || term == "PUB_CONST")
}

# True when TERM labels a file doc, which documents the file and not the
# assignment that happens to follow it (the file-label check judges those).
function is_file_label(term) {
  return (term == "MODULE" || term == "FRAGMENT" || term == "HELP")
}

# True when LINE is a whole-line `#` comment.
function is_comment(line) {
  return (line ~ /^[ \t]*#/)
}

# True when LINE assigns a name at the root of the file or declares an enum.
# A root assignment starts at column zero, so one inside a function body is
# not mistaken for a module's.
function is_assignment(line) {
  return (line ~ /^(readonly[ \t]+|export[ \t]+)?[A-Za-z_][A-Za-z0-9_]*=/ || line ~ /^@enum[ \t]+[A-Za-z_]/)
}

# The name the assignment LINE binds: `__git__REMOTE` from
# `__git__REMOTE=origin`, `versions__LEVEL` from `@enum versions__LEVEL ...`.
function assigned_name(line, __name) {
  __name = line
  sub(/^(readonly|export|@enum)[ \t]+/, "", __name)
  sub(/[=[ \t].*$/, "", __name)
  return __name
}

# True when NAME is a constant's: its last `__` segment is upper case.
function is_constant_name(name, __last) {
  __last = name
  while (index(__last, "__") > 0) {
    __last = substr(__last, index(__last, "__") + 2)
  }
  return (__last ~ /^[A-Z][A-Z0-9_]*$/)
}

# The label the doc of NAME, assigned on LINE, opens on.
function expected_label(name, line, __kind) {
  __kind = is_constant_name(name) ? "CONST" : "VAR"
  if (!library || name ~ /^__/) {
    return __kind
  }
  return "PUB_" __kind
}

# What NAME is to its callers, for the finding's prose.
function reach_of(name) {
  if (!library) {
    return "an entrypoint's"
  }
  if (name ~ /^__/) {
    return "private to its module"
  }
  return "public"
}

# Judges the doc block that just closed, given its follower (empty at end of
# file). One that sits on a root assignment is judged against the name; any
# other may carry any label but an assignment doc's.
function settle_block(follower, __name, __want) {
  awaiting = 0
  if (is_file_label(pending_term)) {
    return
  }
  if (!is_assignment(follower)) {
    if (is_assignment_label(pending_term)) {
      note(pending_at, pending_term " names a variable or constant doc; this block sits on no root assignment")
    }
    return
  }
  __name = assigned_name(follower)
  __want = expected_label(__name, follower)
  if (pending_term == __want) {
    return
  }
  if (is_assignment_label(pending_term)) {
    note(pending_at, pending_term " above " __name ", which is " reach_of(__name) "; open on " __want)
    return
  }
  note(pending_at, "doc above " __name " opens on " pending_term "; the name is " reach_of(__name) ", so it opens on " __want)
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
