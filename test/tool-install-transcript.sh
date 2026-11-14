#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over the modules that install a
tool. The functions that would change this machine are replaced by stubs,
so nothing is installed, downloaded or removed outside a throwaway
directory.

A call is a function of the modules or a command, run as written in a shell
of its own with the modules loaded and this name set for it:

  $SCENE  the throwaway directory. HOME, PROJ and SHELLOPS_TOOLS_HOME are
          directories inside it, and CARGO_HOME, RUSTUP_HOME and
          GITHUB_PATH are unset, so every tool's home is inside it too.

What the call prints and what it logs are the answer together, with the
scene written as <scene> and the path of this shellops as <shellops>. The
other verbs are this harness's, and they nest:

  stubbing <function>[,<function>...] <call>
      the call with each function replaced by one that prints its name
      and its arguments
  answering <function>=<text> <call>
      the call with the function replaced by one that prints the text.
      The text has no space, and a variable in it is expanded.
  failing <function> <call>
      the call with the function replaced by one that fails

Usage: bash test/tool-install-transcript.sh <calls> <module>...

A module is a path under this shellops, for example lib/llvm/_tool.sh.
HELP
)"

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SHELLOPS_DIR="${SHELLOPS_DIR:-$(cd "$TEST_DIR/.." && pwd)}"
export SHELLOPS_DIR
export PROJ="$SHELLOPS_DIR"

# shellcheck source=/dev/null
. "$SHELLOPS_DIR/.envrc"
# shellcheck source=/dev/null
. "$SHELL_GOLDENS_DIR/shell/golden/api.sh"

main() {
  require_usage "$@"
  __main__calls="$(absolute "$1")"
  shift
  import_modules "$@"
  make_scene
  golden__transcribe run_call "$__main__calls"
  rm -rf "$SCENE"
}

: <<'FUN'
The calls file and at least one module are required.
FUN
require_usage() {
  case "${1:-}" in
    -h|--help)
      log "$USAGE"
      exit 0
      ;;
    "")
      error "A calls file is required."
      log "$USAGE"
      exit 2
      ;;
  esac
  if [ "$#" -lt 2 ]; then
    error "At least one module is required."
    log "$USAGE"
    exit 2
  fi
}

: <<'FUN'
Prints the absolute path of a file, so that it is still found once the
working directory has changed.
FUN
absolute() {
  __absolute__dir="$(dirname "$1")"
  __absolute__dir="$(cd "$__absolute__dir" && pwd)"
  printf '%s/%s\n' "$__absolute__dir" "$(basename "$1")"
}

: <<'FUN'
Imports each module, given as a path under this shellops.
FUN
import_modules() {
  for __import_modules__module in "$@"; do
    import "$SHELLOPS_DIR/$__import_modules__module"
  done
}

: <<'FUN'
Makes the scene the calls run in: a throwaway directory that holds HOME,
PROJ and the tools home, with no variable that names a tool's home
anywhere else.
FUN
make_scene() {
  SCENE="$(mktemp -d)"
  mkdir -p "$SCENE/home" "$SCENE/proj"
  export HOME="$SCENE/home"
  export PROJ="$SCENE/proj"
  export SHELLOPS_TOOLS_HOME="$SCENE/tools"
  unset CARGO_HOME RUSTUP_HOME GITHUB_PATH
  cd "$SCENE"
}

: <<'FUN'
Runs one call line: the shell its verbs and its call make, in a subshell
with the modules loaded. What it prints and logs is the answer, and a
failure keeps its status for the transcript.
FUN
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
run_call() {
  __run_call__script="$(script_of "$1")"
  __run_call__answer="$(run_script "$__run_call__script" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(printf '%s\n' "$__run_call__answer" | hide_paths)"
}

: <<'FUN'
Prints the shell that runs one call line: each verb at its start wrapped
around the shell for the rest of the line, and a line with no verb as it
is written.

  script_of 'failing fetch install 1.2.0'
    -> fetch() { return 1; }; install 1.2.0
FUN
script_of() {
  case "${1%% *}" in
    stubbing) stubbing_script "$(golden__argument_of "$1")" ;;
    answering) answering_script "$(golden__argument_of "$1")" ;;
    failing) failing_script "$(golden__argument_of "$1")" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

: <<'FUN'
Prints the shell for a call with functions that print what they were
asked: the comma-separated names at the start of the text, then the rest
of the text as the call.
FUN
stubbing_script() {
  __stubbing_script__rest="$(golden__argument_of "$1")"
  __stubbing_script__rest="$(script_of "$__stubbing_script__rest")"
  printf '%s%s\n' "$(stubs_of "${1%% *}")" "$__stubbing_script__rest"
}

: <<'FUN'
Prints the definition of one stub for each name in a comma-separated
list. Each stub prints its name and its arguments.

  stubs_of fetch,unpack
    -> fetch() { print_asked fetch "$@"; }; unpack() { print_asked unpack "$@"; };
FUN
stubs_of() {
  __stubs_of__ifs="$IFS"
  IFS=,
  for __stubs_of__function in $1; do
    printf '%s() { print_asked %s "$@"; }; ' "$__stubs_of__function" "$__stubs_of__function"
  done
  IFS="$__stubs_of__ifs"
}

: <<'FUN'
Prints the shell for a call with a function that prints a fixed text: the
<function>=<text> at the start of the text, then the rest of the text as
the call.
FUN
answering_script() {
  __answering_script__stub="${1%% *}"
  __answering_script__rest="$(golden__argument_of "$1")"
  __answering_script__rest="$(script_of "$__answering_script__rest")"
  printf '%s() { printf "%%s\\n" "%s"; }; %s\n' \
    "${__answering_script__stub%%=*}" \
    "${__answering_script__stub#*=}" \
    "$__answering_script__rest"
}

: <<'FUN'
Prints the shell for a call with a function that fails: the function's
name at the start of the text, then the rest of the text as the call.
FUN
failing_script() {
  __failing_script__rest="$(golden__argument_of "$1")"
  __failing_script__rest="$(script_of "$__failing_script__rest")"
  printf '%s() { return 1; }; %s\n' "${1%% *}" "$__failing_script__rest"
}

: <<'FUN'
Prints its arguments on one line. A stub calls this with its own name and
the arguments it was given.
FUN
print_asked() {
  printf '%s\n' "$*"
}

: <<'FUN'
Runs a script in a subshell with the modules loaded.
FUN
run_script() {
  (
    eval "$1"
  )
}

: <<'FUN'
Prints its stdin with the scene written as <scene> and the path of this
shellops as <shellops>, so that a transcript reads the same on every
machine.
FUN
hide_paths() {
  sed -e "s|$SCENE|<scene>|g" -e "s|$SHELLOPS_DIR|<shellops>|g"
}

main "$@"
