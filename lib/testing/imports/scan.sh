#!/bin/sh

import "$SHELLOPS_DIR/lib/args/api.sh"

: <<'DOC'
Reading the files a shell file loads, as the shell reads them.

One awk pass over every file of a language answers for all of them: the
shared shell lexer (lib/git/shell_lex.awk) splits each command into words, so
a loading word inside quotes or a heredoc body never counts; continuations.awk
first joins a backslash-continued command into the one line the shell runs;
prefilter.awk spares the lexer every line that can neither open a heredoc nor
load a file; and targets.awk prints the arguments of every command whose word
loads a file.
DOC

__imports_scan__DIR="$SHELLOPS_DIR/lib/testing/imports"

: <<'DOC'
Prints the loads the files under <root> make, one per line as
"<file>TAB<target>": the file relative to <root>, and the target as written,
quotes bound away but variables unexpanded. <loaders> is the struct array
of loading words and <files> the files to read, one per line, relative to
<root>.

  imports_scan_targets "$PROJ" '[".", "import"]' 'lib/git/api.sh'
  ->  lib/git/api.sh<TAB>$SHELLOPS_DIR/lib/structs/api.sh
      lib/git/api.sh<TAB>$SHELLOPS_DIR/lib/string/api.sh

Usage: imports_scan_targets <root> <loaders> <files>
DOC
imports_scan_targets() {
  __imports_scan_targets__loaders="$(@join "$2" ' ')"
  (
    cd "$1" || exit 1
    args_call_with_lines __imports_scan__awk "$3" "$__imports_scan_targets__loaders"
  )
}

: <<'DOC'
Runs the scanner over <files...> in the current directory, with <loaders> the
space-separated loading words. Prints nothing for no files.

Usage: __imports_scan__awk <loaders> [file...]
DOC
__imports_scan__awk() {
  __imports_scan__awk__loaders="$1"
  shift
  [ "$#" -gt 0 ] || return 0

  awk \
    -v loaders="$__imports_scan__awk__loaders" \
    -f "$__imports_scan__DIR/continuations.awk" \
    -f "$__imports_scan__DIR/prefilter.awk" \
    -f "$SHELLOPS_DIR/lib/git/shell_lex.awk" \
    -f "$__imports_scan__DIR/targets.awk" \
    "$@"
}
