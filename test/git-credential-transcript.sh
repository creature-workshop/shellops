#!/usr/bin/env bash
set -euo pipefail

USAGE="$(cat <<'HELP'
Writes the transcript of one calls file over lib/git/credential.sh and
actions/git/credential. The calls run in a throwaway repository with a
throwaway global git configuration, so nothing on this machine names a
helper, and no server is reached: the server is https://forge.example.com,
and the token is in TEST_FORGE_TOKEN, unset until a call sets it.

A call is a function of the module or a command, run as written in a shell
of its own with the module loaded and these names set for it:

  $REPO    the throwaway repository, which PROJ names too
  $SERVER  the server a helper is named for
  $HELPER  the path of actions/git/credential

What the call prints and what it logs are the answer together, with the path
of this shellops written as <shellops>. The other verbs are this harness's,
and they nest:

  asking <call>           the call with git's request for the server on its
                          stdin
  inside <call>           the call with the repository as its working
                          directory
  with NAME=VALUE <call>  the call with that variable exported for it alone
  without NAME <call>     the call with that variable unset for it alone

Usage: bash test/git-credential-transcript.sh <calls>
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

import "$SHELLOPS_DIR/lib/git/credential.sh"

main() {
  require_usage "$@"
  __main__calls="$(absolute "$1")"
  make_scene
  golden__transcribe run_call "$__main__calls"
  rm -rf "$SCENE"
}

: <<'FUN'
The calls file is required.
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
Makes the scene the calls run in: a throwaway repository, which PROJ names
so that the module works on it, a throwaway global git configuration, the
request git writes for the server, and no token. The working directory is
outside every repository, so git run from outside the repository sees the
global configuration alone.
FUN
make_scene() {
  SCENE="$(mktemp -d)"
  REPO="$SCENE/repo"
  # shellcheck disable=SC2034  # the calls read SERVER and HELPER
  SERVER=https://forge.example.com
  # shellcheck disable=SC2034  # the calls read SERVER and HELPER
  HELPER="$SHELLOPS_DIR/actions/git/credential"
  REQUEST="$SCENE/request"

  git init -q "$REPO"
  printf 'protocol=https\nhost=forge.example.com\n\n' > "$REQUEST"
  export PROJ="$REPO"
  export GIT_CONFIG_GLOBAL="$SCENE/gitconfig"
  export GIT_CONFIG_NOSYSTEM=1
  export GIT_TERMINAL_PROMPT=0
  unset TEST_FORGE_TOKEN
  cd "$SCENE"
}

: <<'FUN'
Runs one call line: the shell its verbs and its call make, in a subshell
with the module loaded. What it prints and logs is the answer, and a
failure keeps its status for the transcript.
FUN
# shellcheck disable=SC2034  # the driver reads GOLDEN_ANSWER and GOLDEN_STATUS
run_call() {
  __run_call__script="$(script_of "$1")"
  __run_call__answer="$(run_script "$__run_call__script" 2>&1)" || GOLDEN_STATUS=$?
  GOLDEN_ANSWER="$(printf '%s\n' "$__run_call__answer" | hide_shellops)"
}

: <<'FUN'
Prints the shell that runs one call line: each verb at its start wrapped
around the shell for the rest of the line, and a line with no verb as it
is written.

  script_of 'with TEST_FORGE_TOKEN=t asking git credential fill'
    -> export TEST_FORGE_TOKEN=t; (git credential fill) < "$REQUEST"
FUN
script_of() {
  case "${1%% *}" in
    asking) asking_script "$(golden__argument_of "$1")" ;;
    inside) inside_script "$(golden__argument_of "$1")" ;;
    with) with_script "$(golden__argument_of "$1")" ;;
    without) without_script "$(golden__argument_of "$1")" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

: <<'FUN'
Prints the shell for a call with git's request for the server on its stdin.
FUN
asking_script() {
  __asking_script__rest="$(script_of "$1")"
  # shellcheck disable=SC2016  # the $-expression is for the eval that runs the call
  printf '(%s) < "$REQUEST"\n' "$__asking_script__rest"
}

: <<'FUN'
Prints the shell for a call with the repository as its working directory.
FUN
inside_script() {
  __inside_script__rest="$(script_of "$1")"
  # shellcheck disable=SC2016  # the $-expression is for the eval that runs the call
  printf 'cd "$REPO" && %s\n' "$__inside_script__rest"
}

: <<'FUN'
Prints the shell for a call with one variable exported for it: the
NAME=VALUE at the start of the text, then the rest of the text as the call.
FUN
with_script() {
  __with_script__rest="$(golden__argument_of "$1")"
  __with_script__rest="$(script_of "$__with_script__rest")"
  printf 'export %s; %s\n' "${1%% *}" "$__with_script__rest"
}

: <<'FUN'
Prints the shell for a call with one variable unset for it: the NAME at the
start of the text, then the rest of the text as the call.
FUN
without_script() {
  __without_script__rest="$(golden__argument_of "$1")"
  __without_script__rest="$(script_of "$__without_script__rest")"
  printf 'unset %s; %s\n' "${1%% *}" "$__without_script__rest"
}

: <<'FUN'
Runs a script in a subshell with the module loaded.
FUN
run_script() {
  (
    eval "$1"
  )
}

: <<'FUN'
Prints its stdin with the path of this shellops written as <shellops>, so
that a transcript reads the same on every machine.
FUN
hide_shellops() {
  sed "s|$SHELLOPS_DIR|<shellops>|g"
}

main "$@"
