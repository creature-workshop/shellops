# Flags a file-scope heredoc DOC block in a file that also defines USAGE.
# For a bash CLI entrypoint, USAGE is the file documentation; a top-of-file
# `: <<'DOC'` block duplicates or drifts from --help.
#
# File scope is the prefix before the first function definition. A DOC
# immediately above a function (blank and comment lines in between do not
# count) is a function doc-block — mandatory house style — and is not this
# check. Heredoc bodies are skipped so USAGE="$(cat <<EOF ...)" and prose
# inside a DOC are not mistaken for assignments or function openers. A
# `# doc-comment-check: allow` marker on the file-scope DOC, or within three
# lines above it, exempts it.
#
# Loaded with the shared scanner runtime:
# `awk -f scan.awk -f usage_file_doc_scan.awk`.
#
# Emits "<name>:<lineno>: <message>" anchored to the file-scope DOC opener.
# Vars: -v fname=<display name> (default FILENAME); -v added=<csv of line
# numbers> restricts output to findings whose DOC opener or USAGE assignment
# is in the set (the --added-only mode).

# Same predicate as doc_comment_scan.awk: `name() ...` or `function name ...`,
# including the @-sigil structs verbs.
function is_func_def(line) {
  return (line ~ /^[ \t]*[A-Za-z_@][A-Za-z0-9_@]*[ \t]*\(\)/ \
       || line ~ /^[ \t]*function[ \t]+[A-Za-z_@]/)
}

function is_usage_assign(line) {
  return (line ~ /^[ \t]*USAGE=/)
}

# The discarded-heredoc doc form (`: <<'DOC'`), not USAGE="$(cat <<EOF".
function is_file_doc_opener(line) {
  return (line ~ /^[ \t]*:[ \t]*<</)
}

function is_blank_or_comment(line) {
  if (line ~ /^[ \t]*$/) {
    return 1
  }
  if (line ~ /^[ \t]*#/) {
    return 1
  }
  return 0
}

function usage_file_doc_in_scope() {
  if (!have_filter) {
    return 1
  }
  if (doc_at in added_set) {
    return 1
  }
  if (usage_at in added_set) {
    return 1
  }
  return 0
}

function confirm_pending_file_doc() {
  if (doc_at == 0) {
    doc_at = pending_doc_at
  }
  pending_doc_at = 0
  awaiting_after_doc = 0
}

function dismiss_pending_doc() {
  pending_doc_at = 0
  awaiting_after_doc = 0
}

# A closing delimiter leaves the heredoc body. Where the body was a candidate
# DOC block, the next significant line decides what that block documents.
function close_heredoc_if_ended() {
  if (!closes_heredoc($0)) {
    return
  }
  in_heredoc = 0
  if (pending_doc_at != 0) {
    awaiting_after_doc = 1
  }
}

function open_heredoc_if_started() {
  if (opens_heredoc($0)) {
    in_heredoc = 1
  }
}

function capture_allow_marker() {
  if ($0 ~ /doc-comment-check:[ \t]*allow/) {
    allow_at = FNR
  }
}

# The first significant line below a candidate DOC settles it: a function
# definition makes it that function's doc block, anything else leaves it as
# file documentation.
function resolve_pending_doc() {
  if (!awaiting_after_doc) {
    return
  }
  if (is_blank_or_comment($0)) {
    return
  }
  if (is_func_def($0)) {
    dismiss_pending_doc()
  } else {
    confirm_pending_file_doc()
  }
}

function record_file_doc_opener() {
  if (file_scope && is_file_doc_opener($0)) {
    pending_doc_at = FNR
  }
}

# Only the first USAGE assignment is reported.
function record_usage_assign() {
  if (is_usage_assign($0) && usage_at == 0) {
    usage_at = FNR
  }
}

# File scope ends at the first function definition, and a DOC still awaiting a
# verdict there belongs to that function.
function leave_file_scope_at_func_def() {
  if (!file_scope || !is_func_def($0)) {
    return
  }
  file_scope = 0
  dismiss_pending_doc()
}

function usage_file_doc_scan_line() {
  if (in_heredoc) {
    close_heredoc_if_ended()
    return
  }

  capture_allow_marker()
  resolve_pending_doc()
  record_file_doc_opener()
  record_usage_assign()
  leave_file_scope_at_func_def()
  open_heredoc_if_started()
}

BEGIN {
  have_filter = (added != "")
  if (have_filter) {
    __n = split(added, __a, ",")
    for (__i = 1; __i <= __n; __i++) {
      if (__a[__i] != "") {
        added_set[__a[__i] + 0] = 1
      }
    }
  }
}

FNR == 1 {
  in_heredoc = 0
  file_scope = 1
  doc_at = 0
  usage_at = 0
  pending_doc_at = 0
  awaiting_after_doc = 0
  allow_at = -100
}

{
  usage_file_doc_scan_line()
}

END {
  if (awaiting_after_doc && doc_at == 0) {
    doc_at = pending_doc_at
  }
  if (doc_at != 0 && usage_at != 0 && allow_at < doc_at - 3 && usage_file_doc_in_scope()) {
    note(doc_at, "file-scope DOC block in a file that defines USAGE; USAGE is the file doc")
  }
}
