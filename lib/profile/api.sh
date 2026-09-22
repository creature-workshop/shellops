#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'MODULE'
Profilers: what one command costs, measured by whichever profiler is named.

A profiler is a plugin of kind profile (lib/kinds/api.sh says how a kind
loads), a file named <name>.profile.op.sh defining @profile.<name>() with
these roles:

  @summary                 What the profiler measures, in one line. This is
                           what --list prints.
  @needs                   The programs the profiler runs, as a struct array.
                           ops profile refuses to run a profiler whose needs
                           are off the PATH, naming what to install.
  @run <trace> <command>   Runs the command under the profiler, writing what
                           it recorded to the file <trace>. Returns the
                           command's own status.
  @report <trace>          Renders the recording at <trace> to stdout.

Importing this module loads every profiler under lib/.
MODULE

__profile__ROLES="summary needs run report"
__profile__REQUIRED="summary run report"

: <<'PUB_FUN'
Loads and registers the profiler <name>, whose plugin file has been
imported. See kinds_load.
PUB_FUN
profile_load() {
  kinds_load profile "$1" "$__profile__ROLES" "$__profile__REQUIRED"
}

: <<'PUB_FUN'
Finds and loads every profiler under <root>. See kinds_scan.
PUB_FUN
profile_load_profilers() {
  kinds_scan profile "$1" "$__profile__ROLES" "$__profile__REQUIRED"
}

: <<'PUB_FUN'
Prints the names of every profiler, as a struct array, in load order.
PUB_FUN
profile_names() {
  kinds_names profile
}

: <<'PUB_FUN'
Prints the profiler <name>'s @summary: what it measures, in one line.
PUB_FUN
profile_summary() {
  kinds_call profile "$1" summary
}

: <<'PUB_FUN'
Runs the profiler <name>'s @run: records <command> to <trace>, returning the
command's own status.

Usage: profile_run <name> <trace> <command...>
PUB_FUN
profile_run() {
  __profile__run__name="$1"
  shift
  kinds_call profile "$__profile__run__name" run "$@"
}

: <<'PUB_FUN'
Runs the profiler <name>'s @report: renders the recording at <trace>.

Usage: profile_report <name> <trace>
PUB_FUN
profile_report() {
  kinds_call profile "$1" report "$2"
}

: <<'PUB_FUN'
Prints one line per profiler: its name and what it measures. This is what
--list prints.
PUB_FUN
profile_describe() {
  @foreach __profile__describe "$(profile_names)"
}

: <<'FUN'
@foreach callback: prints the --list line for the wrapped profiler <name>.
FUN
__profile__describe() {
  __profile__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__profile__describe__name" \
    "$(profile_summary "$__profile__describe__name")"
}

profile_load_profilers "$SHELLOPS_DIR/lib"
