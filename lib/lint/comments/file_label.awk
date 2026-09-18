# Flags a library file whose file doc does not say what the file is to its
# importers, a MODULE or FRAGMENT label anywhere but on a file doc, and an
# import of a FRAGMENT from outside its module. Loaded with the scanner runtime
# and the doc-block library:
#   awk -v root=<repository root> -f scan.awk -f doc_block.awk -f file_label.awk
#
# The file doc is the first doc block in a file that comes before its first
# function definition and does not sit on one. In a library file -- one under
# lib/ or interpreter/ that is not a plugin (*.op.sh) -- it opens on MODULE when
# a consumer imports the file and on FRAGMENT when only its own module does
# (ADR 000034). The lowering keys on that label to place the doc in the tree,
# so the two labels name a file doc and nothing else, in any file.
#
# A fragment is its module's own, the module being the directory the file sits
# in. An import of one from a file in another directory is the private reach
# ADR 000031 names, reported on the importing line. Only the files given are
# read, so an importer outside them goes unseen until the full sweep; the
# verdict waits for the end, once every file has been read.
#
# Emits "<name>:<lineno>: <message>". Vars: -v root=<dir> keys the files under
# the repository root; -v fname=<display name> (default FILENAME).

# The file's key: its path under the repository root, `lib/git/api.sh`. A path
# outside the root is keyed from its last lib/ or interpreter/ component, so a
# fixture written elsewhere is still a library file; a path with neither is
# not one and keys to nothing.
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

# The directory a key sits in: `lib/git` for `lib/git/api.sh`.
function dir_of(key) {
  sub(/\/[^\/]*$/, "", key)
  return key
}

# True when KEY is a library file: under lib/ or interpreter/, and not a
# plugin, whose doc the kind lowering carries.
function is_library(key) {
  return (key ~ /^(lib|interpreter)\// && key !~ /\.op\.sh$/)
}

# True when TERM is one of the two labels a file doc opens on.
function is_file_label(term) {
  return (term == "MODULE" || term == "FRAGMENT")
}

# True when LINE is a whole-line comment, where a path is prose and not an
# import.
function is_comment(line) {
  return (line ~ /^[ \t]*#/)
}

# Records every library path LINE imports as an edge from this file's
# directory, so the fragment reach is judged once every file has been read.
function record_imports(line, __path) {
  while (match(line, /\$SHELLOPS_DIR\/(lib|interpreter)\/[A-Za-z0-9_.\/-]+\.sh/)) {
    __path = substr(line, RSTART + 14, RLENGTH - 14)
    edges++
    edge_file[edges] = display_name()
    edge_line[edges] = FNR
    edge_dir[edges] = dir_of(file_key(FILENAME))
    edge_target[edges] = __path
    line = substr(line, RSTART + RLENGTH)
  }
}

# Judges the doc block opening on this line. The first one in a file, met
# before any function, is the file doc once its follower confirms it; every
# other block may carry any label but a file doc's.
function judge_doc_opener() {
  if (!first_doc_seen) {
    first_doc_seen = 1
    if (functions_seen == 0) {
      pending_first = 1
      pending_at = FNR
      pending_term = term
      in_doc = 1
      return
    }
  }
  if (is_file_label(term)) {
    note(FNR, term " names a file doc; this block is not the file's first, or a function comes before it")
  }
}

# Settles the first doc block from the first non-blank line after it (empty
# at end of file). One that sits on a function documents the function; any
# other is the file doc, and a library file's opens on MODULE or FRAGMENT.
function settle_first_doc(follower) {
  awaiting = 0
  pending_first = 0
  if (is_func_def(follower)) {
    if (is_file_label(pending_term)) {
      note(pending_at, pending_term " names a file doc; this block sits on a function")
    }
    return
  }
  if (!library) {
    if (is_file_label(pending_term)) {
      note(pending_at, pending_term " names a library file's doc; this file is not under lib/ or interpreter/")
    }
    return
  }
  if (!is_file_label(pending_term)) {
    note(pending_at, "file doc opens on " pending_term "; a library file's opens on MODULE when consumers import it, FRAGMENT when only its module does")
    return
  }
  label[key] = pending_term
}

# Reports every import of a FRAGMENT from a directory other than its own.
function report_fragment_reach(__i, __target) {
  for (__i = 1; __i <= edges; __i++) {
    __target = edge_target[__i]
    if (!(__target in label) || label[__target] != "FRAGMENT") {
      continue
    }
    if (edge_dir[__i] == dir_of(__target)) {
      continue
    }
    printf "%s:%d: %s\n", edge_file[__i], edge_line[__i],
      "imports " __target ", a FRAGMENT of " dir_of(__target) "; only its own module imports a fragment"
  }
}

# Resets to the state a fresh file starts in.
function begin_file() {
  key = file_key(FILENAME)
  library = is_library(key)
  functions_seen = 0
  first_doc_seen = 0
  pending_first = 0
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

  if (awaiting && !is_blank($0)) {
    settle_first_doc($0)
  }

  if (is_comment($0)) {
    next
  }

  record_imports($0)

  if (is_func_def($0)) {
    functions_seen++
  }

  if (opens_heredoc($0)) {
    in_heredoc = 1
    if (is_doc_opener($0)) {
      judge_doc_opener()
    }
  }
}

END {
  if (awaiting) {
    settle_first_doc("")
  }
  report_fragment_reach()
}
