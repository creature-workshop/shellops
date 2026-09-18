#!/bin/sh

: <<'DOC'
The compiled bundle: an owner's compiled tree as one POSIX shell program at
<owner>/.ops/@, tracked in place of the tree, and written back under
<owner>/.ops/__compiled__/ by running it (ADR 000034).

A bundle opens on its format line, then inlines the function that writes a
file from a quoted heredoc with the shell's builtins (lib/bundle/write.sh),
then carries each file of the tree in LC_ALL=C path order: the directory the
file needs, once per directory, and its text. No mode, owner or time is
recorded, so one tree packs to the same bytes wherever it is packed, and
nothing reads an archive: unpacking a bundle is running it in the directory
the tree belongs at, which starts a subprocess per directory and none per
file. A file ends on one newline when it is written back, whatever it ended
on when packed, and a compiled path holds no quote.

  bundle__pack .ops/__compiled__
    ->  # ops bundle 1
        __bundle__write() { ... }
        mkdir -p 'lib/structs/types'
        __bundle__write 'lib/structs/types/bool.type.sh' <<'__OPS_BUNDLE__'
        ...
        __OPS_BUNDLE__

.envrc loads this module before the structs library, whose scalars are
themselves bundled, so it speaks in paths and plain shell alone.
DOC

# The words a bundle's format line opens with, and the one format this
# module writes and reads; a bundle of any other is refused, never guessed at.
__bundle__MARKER='# ops bundle'
__bundle__FORMAT=1

# The heredoc delimiter every file in a bundle is written from. A file
# holding it as a line of its own cannot be bundled, and packing says so.
__bundle__DELIMITER='__OPS_BUNDLE__'

# The function a bundle writes its files with, inlined from this file.
__bundle__WRITE='__bundle__write'
__bundle__WRITER="$SHELLOPS_DIR/lib/bundle/write.sh"

# Where an owner keeps its bundle: the one file under .ops (ADR 000011) that
# is generated and tracked, named with the character the structs API and the
# op adaptors already mark themselves with (ADR 000034).
__bundle__FILE='.ops/@'

: <<'DOC'
Sets __bundle__path__file to the bundle of the owner <dir>: <dir>/.ops/@.
Sets a variable rather than printing, so the question every shell asks at
startup forks nothing.

  bundle__path "$SHELLOPS_DIR"  ->  $SHELLOPS_DIR/.ops/@

Usage: bundle__path <owner>
DOC
bundle__path() {
  __bundle__path__file="$1/$__bundle__FILE"
}

: <<'DOC'
Prints every file under the tree <dir>, one per line, as a path relative to
<dir> in LC_ALL=C order, the order a bundle carries them in. Prints nothing
when <dir> does not exist.

  bundle__files .ops/__compiled__
    ->  lib/structs/types/bool.type.sh
        lib/structs/types/int.type.sh

Usage: bundle__files <dir>
DOC
bundle__files() {
  [ -d "$1" ] || return 0
  (cd "$1" && find . -type f) \
    | sed 's|^\./||' \
    | LC_ALL=C sort
}

: <<'DOC'
Prints every file under the tree <dir> a bundle cannot carry, one per line
as a path relative to <dir>: the files holding the heredoc delimiter as a
line of their own. Prints nothing when every file can be carried.

Usage: bundle__collisions <dir>
DOC
bundle__collisions() {
  [ -d "$1" ] || return 0
  find "$1" -type f -exec grep -lxF -- "$__bundle__DELIMITER" {} + \
    | sed "s|^$1/||" \
    | LC_ALL=C sort
}

: <<'DOC'
Prints the bundle of the tree <dir>. Fails, naming each file and the
delimiter, when a file holds the heredoc delimiter as a line of its own.

Usage: bundle__pack <dir>
DOC
bundle__pack() {
  __bundle__pack__collisions="$(bundle__collisions "$1")"
  if [ -n "$__bundle__pack__collisions" ]; then
    error "bundle: a file holding $__bundle__DELIMITER as a line of its own cannot be carried:"
    log "$__bundle__pack__collisions"
    return 1
  fi

  __bundle__preamble
  __bundle__pack__dir=""
  while IFS= read -r __bundle__pack__rel; do
    [ -n "$__bundle__pack__rel" ] || continue
    __bundle__entry "$1" "$__bundle__pack__rel" "$__bundle__pack__dir"
    __bundle__pack__dir="$__bundle__dir_of__dir"
  done <<EOF
$(bundle__files "$1")
EOF
}

: <<'DOC'
Prints what every bundle opens on: the format line, then the writer every
file is written with.
DOC
__bundle__preamble() {
  printf '%s %s\n' "$__bundle__MARKER" "$__bundle__FORMAT"
  cat "$__bundle__WRITER"
}

: <<'DOC'
Prints the bundle's entry for the file <path> of the tree <dir>: the
directory it needs, unless <last> is that directory already, then the
writer call and the file's text in a quoted heredoc. Leaves the file's
directory in __bundle__dir_of__dir for the caller to carry to the next.

  __bundle__entry .ops/__compiled__ lib/greet.sh ""
    ->  mkdir -p 'lib'
        __bundle__write 'lib/greet.sh' <<'__OPS_BUNDLE__'
        hello() { :; }
        __OPS_BUNDLE__

Usage: __bundle__entry <dir> <path> <last>
DOC
__bundle__entry() {
  __bundle__dir_of "$2"
  if [ "$__bundle__dir_of__dir" != "$3" ]; then
    printf "mkdir -p '%s'\n" "$__bundle__dir_of__dir"
  fi
  printf "%s '%s' <<'%s'\n" "$__bundle__WRITE" "$2" "$__bundle__DELIMITER"
  cat "$1/$2"
  __bundle__close_line "$1/$2"
  printf '%s\n' "$__bundle__DELIMITER"
}

: <<'DOC'
Sets __bundle__dir_of__dir to the directory of the relative path <path>,
'.' when it names a file at the tree's root. Sets a variable rather than
printing, so a pack forks nothing per file for it.

  __bundle__dir_of lib/greet.sh  ->  lib
  __bundle__dir_of about.sh      ->  .
DOC
__bundle__dir_of() {
  case "$1" in
    */*) __bundle__dir_of__dir="${1%/*}" ;;
    *) __bundle__dir_of__dir="." ;;
  esac
}

: <<'DOC'
Prints a newline when the file <path> does not end on one, so the heredoc
delimiter that follows its text sits on a line of its own.
DOC
__bundle__close_line() {
  if [ -n "$(tail -c 1 "$1")" ]; then
    printf '\n'
  fi
}

: <<'DOC'
Prints the format the bundle <file>'s first line names, and nothing when
that line is no format line at all. Reads the one line with a builtin, so
asking forks nothing.

  bundle__format .ops/@  ->  1

Usage: bundle__format <file>
DOC
bundle__format() {
  __bundle__format__line=""
  IFS= read -r __bundle__format__line < "$1" || true
  case "$__bundle__format__line" in
    "$__bundle__MARKER "*) printf '%s\n' "${__bundle__format__line#"$__bundle__MARKER" }" ;;
  esac
}

: <<'DOC'
Fails, naming the bundle <file>'s format and the one this module reads,
when the two differ; a file opening on no format line fails the same way.

Usage: bundle__require_format <file>
DOC
bundle__require_format() {
  __bundle__require_format__format="$(bundle__format "$1")"
  if [ -z "$__bundle__require_format__format" ]; then
    error "$1: opens on no bundle format line; this shellops reads format $__bundle__FORMAT"
    return 1
  fi
  if [ "$__bundle__require_format__format" != "$__bundle__FORMAT" ]; then
    error "$1: bundle format $__bundle__require_format__format; this shellops reads format $__bundle__FORMAT"
    return 1
  fi
}

: <<'DOC'
Replaces the tree at <dir> with the files the bundle <file> carries. The
bundle runs in a fresh directory that takes the tree's place only once it
is whole, so an unpack that dies leaves the tree as it was, and one that
finishes leaves nothing an earlier unpack wrote. Fails, naming both
formats, when the bundle's format is not the one this module reads.

Usage: bundle__unpack <file> <dir>
DOC
bundle__unpack() {
  bundle__require_format "$1" || return 1
  __bundle__absolute "$1"
  __bundle__unpack__fresh="$2.$$"

  rm -rf "$__bundle__unpack__fresh"
  mkdir -p "$__bundle__unpack__fresh"
  if ! (cd "$__bundle__unpack__fresh" && set -e && . "$__bundle__absolute__path"); then
    rm -rf "$__bundle__unpack__fresh"
    error "$1: did not unpack; the tree at $2 is as it was"
    return 1
  fi
  rm -rf "$2"
  mv "$__bundle__unpack__fresh" "$2"
}

: <<'DOC'
Sets __bundle__absolute__path to <path> as an absolute path, so the bundle
can be sourced from inside the directory it unpacks into.
DOC
__bundle__absolute() {
  case "$1" in
    /*) __bundle__absolute__path="$1" ;;
    *) __bundle__absolute__path="$PWD/$1" ;;
  esac
}

: <<'DOC'
Unpacks the owner <dir>'s bundle into its compiled tree, where the importer
reads it, and does nothing when the owner carries no bundle. What ops
install runs for shellops and for the project, so a checkout carrying the
bundle alone imports every compiled module.

Usage: bundle__unpack_owner <owner>
DOC
bundle__unpack_owner() {
  bundle__path "$1"
  [ -f "$__bundle__path__file" ] || return 0
  import_compiled_root "$1"
  bundle__unpack "$__bundle__path__file" "$__import_compiled_root__path"
}

: <<'DOC'
Unpacks the owner <dir>'s bundle unless its compiled tree already stands
and is no older than the bundle. What .envrc runs at startup: the first
shell after a checkout, a pull or a compile lays the tree down, and every
shell after it asks the disk one question and forks nothing. An owner with
no bundle, or a tree newer than its bundle, is left alone, which is what
keeps a tree ops compile --unpacked wrote in place.

Usage: bundle__ensure <owner>
DOC
# shellcheck disable=SC3013  # -nt is a test every sh in use answers, and the one that costs no fork
bundle__ensure() {
  bundle__path "$1"
  [ -f "$__bundle__path__file" ] || return 0
  import_compiled_root "$1"
  if [ -d "$__import_compiled_root__path" ] && [ ! "$__bundle__path__file" -nt "$__import_compiled_root__path" ]; then
    return 0
  fi
  bundle__unpack "$__bundle__path__file" "$__import_compiled_root__path"
}
