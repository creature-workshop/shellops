#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'DOC'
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
DOC

__profile__ROLES="summary needs run report"
__profile__REQUIRED="summary run report"

: <<'DOC'
Loads and registers the profiler <name>, whose plugin file has been
imported. See kinds_load.
DOC
profile_load() {
  kinds_load profile "$1" "$__profile__ROLES" "$__profile__REQUIRED"
}

: <<'DOC'
Finds and loads every profiler under <root>. See kinds_scan.
DOC
profile_load_profilers() {
  kinds_scan profile "$1" "$__profile__ROLES" "$__profile__REQUIRED"
}

: <<'DOC'
Prints the names of every profiler, as a struct array, in load order.
DOC
profile_names() {
  kinds_names profile
}

: <<'DOC'
Prints the profiler <name>'s @summary: what it measures, in one line.
DOC
profile_summary() {
  kinds_call profile "$1" summary
}

: <<'DOC'
Prints the programs the profiler <name> needs that are off the PATH, as a
struct array. Empty when it can run.
DOC
profile_missing_needs() {
  kinds_missing_needs profile "$1"
}

: <<'DOC'
Runs the profiler <name>'s @run: records <command> to <trace>, returning the
command's own status.

Usage: profile_run <name> <trace> <command...>
DOC
profile_run() {
  __profile_run__name="$1"
  shift
  kinds_call profile "$__profile_run__name" run "$@"
}

: <<'DOC'
Runs the profiler <name>'s @report: renders the recording at <trace>.

Usage: profile_report <name> <trace>
DOC
profile_report() {
  kinds_call profile "$1" report "$2"
}

: <<'DOC'
Prints one line per profiler: its name and what it measures. This is what
--list prints.
DOC
profile_describe() {
  @foreach __profile__describe "$(profile_names)"
}

: <<'DOC'
@foreach callback: prints the --list line for the wrapped profiler <name>.
DOC
__profile__describe() {
  __profile__describe__name="$(@unwrap "$1")"
  printf '%-12s %s\n' \
    "$__profile__describe__name" \
    "$(profile_summary "$__profile__describe__name")"
}

profile_load_profilers "$SHELLOPS_DIR/lib"
