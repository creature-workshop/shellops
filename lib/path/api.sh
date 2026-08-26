#!/bin/sh

:<<'DOC'
The path API: pathname arithmetic and the glob patterns that match pathnames.

A pathname is a string with OS filename semantics layered on it -- slashes
separate components, a trailing component has a stem and an extension, a
directory name stands for everything beneath it, and a shell glob matches a
component. Those rules are not properties of a data structure, so they are not
structs' business; a future non-jq structs backend should not have to carry
them.

The rules themselves are jq defs in jq/path.jq, because every consumer applies
them to whole lists of paths at once and a per-path shell call is the cost this
module exists to avoid. A caller puts them in scope by passing this module's
lib dir to jq and including the module:

  import "$SHELLOPS_DIR/lib/path/api.sh"
  @jq "$filter" "$paths" -L "$__path__JQLIB"

and, in the filter, `include "path";`. jq resolves includes only for the file
that writes them, so each filter names the module itself.
DOC

:<<'DOC'
Absolute path to this module's directory. POSIX sh has no $BASH_SOURCE, so we
derive it from SHELLOPS_DIR, which .envrc exports (from its own location) just
before sourcing this file -- it always tracks the real install location, even
when callers relocate the tree (e.g. install tests).
DOC
__path__DIR="$SHELLOPS_DIR/lib/path"

:<<'DOC'
The importable jq module library (DEFS-ONLY path.jq lives here). Passed to jq
via -L by callers whose filters `include "path"`. The -L search-path flag is
the reliable import mechanism on jq 1.8; relative `include {search:"$ORIGIN"}`
is broken there.
DOC
__path__JQLIB="$__path__DIR/jq"
