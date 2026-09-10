#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/args/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'DOC'
What one file is, for the linter: its language (shell, awk or jq), its scope
(code or tests), and whether it is a file the linter reads at all. Every check
sees a file the same way because every check asks this module.

The answer for a file is one listing line: language, scope and path, separated
by tabs. Paths with a newline or a tab in them cannot ride in that line, so
ops lint refuses them.
DOC

__lint_classify__NL="
"
__lint_classify__TAB="$(printf '\t')"

: <<'DOC'
Prints true when <path> has no newline and no tab in it, false otherwise.
DOC
lint_is_plain_path() {
  case "$1" in
    *"$__lint_classify__NL"*|*"$__lint_classify__TAB"*) @false ;;
    *) @true ;;
  esac
}

: <<'DOC'
Prints the language of the file at <path>: shell for .sh, .bats or a shell
shebang, awk for .awk, jq for .jq. Prints nothing for any other file.
DOC
lint_language() {
  case "$1" in
    *.sh|*.bats)
      printf 'shell\n'
      return 0
      ;;
    *.awk)
      printf 'awk\n'
      return 0
      ;;
    *.jq)
      printf 'jq\n'
      return 0
      ;;
  esac

  if @is_true "$(__lint_classify__has_shell_shebang "$1")"; then
    printf 'shell\n'
  fi
}

: <<'DOC'
Prints true when the first line of <path> is a shell shebang (#!/bin/sh,
#!/usr/bin/env bash, ...). Prints false otherwise, or when the file cannot be
read.
DOC
__lint_classify__has_shell_shebang() {
  __lint_classify__has_shell_shebang__first=""
  if [ -f "$1" ]; then
    IFS= read -r __lint_classify__has_shell_shebang__first < "$1" || true
  fi

  case "$__lint_classify__has_shell_shebang__first" in
    '#!'*sh|'#!'*sh' '*) @true ;;
    *) @false ;;
  esac
}

: <<'DOC'
Prints true when one of <path>'s directories is named as one of the <tree>
names, false otherwise. Only whole names count: with tree "test",
testing/x.sh and lib/test.sh are both false.

Usage: lint_is_test_path <path> [tree...]
DOC
lint_is_test_path() {
  __lint_is_test_path__path="/$1/"
  shift

  for __lint_is_test_path__tree in "$@"; do
    case "$__lint_is_test_path__path" in
      *"/$__lint_is_test_path__tree/"*)
        @true
        return 0
        ;;
    esac
  done

  @false
}

: <<'DOC'
Prints true when <rel> is one of the <prefix> directories or a path under one,
false otherwise. Only whole names count: with prefix "test", testing/x.sh is
false.

Usage: lint_rel_is_excluded <rel> [prefix...]
DOC
lint_rel_is_excluded() {
  __lint_rel_is_excluded__rel="$1"
  shift

  for __lint_rel_is_excluded__prefix in "$@"; do
    case "$__lint_rel_is_excluded__rel" in
      "$__lint_rel_is_excluded__prefix"|"$__lint_rel_is_excluded__prefix"/*)
        @true
        return 0
        ;;
    esac
  done

  @false
}

: <<'DOC'
Prints <path> relative to PROJ when it is under PROJ, and <path> unchanged
otherwise.
DOC
lint_rel_path() {
  case "$1" in
    "$PROJ"/*)
      printf '%s\n' "${1#"$PROJ"/}"
      ;;
    *)
      printf '%s\n' "$1"
      ;;
  esac
}

: <<'DOC'
Prints the listing line for the file at <path>, or nothing when it is not a
shell, awk or jq file. The scope is tests when the PROJ-relative path is under
one of the test <trees> (given one per line), and code otherwise. Reading the
relative path means a PROJ that itself sits under a directory named test does
not make every file a test.

    lint_classify /repo/test/x.bats test  ->  shell<TAB>tests<TAB>/repo/test/x.bats

Usage: lint_classify <path> <trees>
DOC
lint_classify() {
  __lint_classify__language="$(lint_language "$1")"
  @defined "$__lint_classify__language" || return 0

  __lint_classify__rel="$(lint_rel_path "$1")"
  if @is_true "$(args_call_with_lines lint_is_test_path "$2" "$__lint_classify__rel")"; then
    __lint_classify__scope=tests
  else
    __lint_classify__scope=code
  fi

  printf '%s\t%s\t%s\n' \
    "$__lint_classify__language" \
    "$__lint_classify__scope" \
    "$1"
}
