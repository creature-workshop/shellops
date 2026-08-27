# Succeeds when any command in the input merges a pull/merge request from a
# forge CLI: a segment whose command word is glab or gh followed by mr/pr and
# merge. Loaded after lib/git's shell_lex.awk, whose lexing keeps quoted
# arguments and heredoc bodies from ever standing as commands. Signals by
# exit status, as a standalone awk program answering yes/no does.

{
  judge_record()
}

END {
  exit !found
}

function judge_record(__s) {
  for (__s = 1; __s <= nsegs; __s++) {
    if (segment_merges_pr(__s)) {
      found = 1
    }
  }
}

# True when segment s runs a forge CLI's PR-merge subcommand, flags between
# the words notwithstanding.
function segment_merges_pr(s, __i, __sub) {
  __i = command_index(s)
  if (__i == 0) {
    return 0
  }
  __sub = pr_subcommand(words[__i])
  if (__sub == "") {
    return 0
  }
  __i = next_positional(s, __i)
  if (__i == 0 || words[__i] != __sub) {
    return 0
  }
  __i = next_positional(s, __i)
  return __i != 0 && words[__i] == "merge"
}

# The PR subcommand of the forge CLI the word names, or nothing.
function pr_subcommand(word) {
  if (is_program(word, "glab")) {
    return "mr"
  }
  if (is_program(word, "gh")) {
    return "pr"
  }
  return ""
}

# The index of the next non-flag word of segment s after index i, or 0.
function next_positional(s, i, __j) {
  for (__j = i + 1; __j <= nwords; __j++) {
    if (seg[__j] != s) {
      return 0
    }
    if (words[__j] ~ /^-/) {
      continue
    }
    return __j
  }
  return 0
}
