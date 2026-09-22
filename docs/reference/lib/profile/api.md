# lib/profile/api.sh (module)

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

## Public functions

### `profile_load`

Loads and registers the profiler <name>, whose plugin file has been
imported. See kinds_load.

### `profile_load_profilers`

Finds and loads every profiler under <root>. See kinds_scan.

### `profile_names`

Prints the names of every profiler, as a struct array, in load order.

### `profile_summary`

Prints the profiler <name>'s @summary: what it measures, in one line.

### `profile_run`

Runs the profiler <name>'s @run: records <command> to <trace>, returning the
command's own status.

Usage: profile_run <name> <trace> <command...>

### `profile_report`

Runs the profiler <name>'s @report: renders the recording at <trace>.

Usage: profile_report <name> <trace>

### `profile_describe`

Prints one line per profiler: its name and what it measures. This is what
--list prints.

## Private functions

- `__profile__describe`

