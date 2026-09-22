# 000031 — A function's name says which module owns it and whether a caller may reach it

2026-09-15

## Context

Shell has no namespace. Every function a module defines lands in the one
global table beside every other module's, and nothing but the name tells a
reader which module `absorb_review` belongs to or whether that module means
callers to use it. A tool that derives the library's public documentation
from its source has the same problem: it has nothing but the names to sort a
module's contract from its plumbing.

The practice across `lib/` joins the module to the name with one underscore,
`testing__metrics__collect`, which a reader cannot split: `testing_metrics`
owning `collect`, or `testing` owning `metrics_collect`, both read the same.
Words inside a name are joined the same way, so the single underscore says
nothing about where a segment ends.

## Decision

A name is segments joined by a double underscore. A segment is one word or
several joined by a single underscore, and never contains a double one, so
every name splits one way.

- The namespace is the module's path under `lib/`, one segment per
  directory: `lib/testing/metrics` is `testing__metrics`. A file inside a
  module that is a concern of its own adds a segment: `collect.sh` under it
  is `testing__metrics__collect`.
- A public function, one a caller outside the module imports and calls, is
  the namespace then the name: `testing__metrics__collect`,
  `string__ends_with`, `time__utc_timestamp_days_ago`. The last segment is
  the function; everything before it is where it lives. The module's
  `api.sh` lists them.
- A private function, one only the module itself calls, is the same with a
  leading double underscore: `__testing__metrics__read`,
  `__testing__metrics__collect__absorb_review`. The leading mark is the one
  difference between public and private, and nothing outside the module
  spells such a name.
- A constant is a private name whose last segment is upper case:
  `__testing__metrics__SCHEMA`. A value another module needs reaches it
  through a public function or as an argument, never by name. The one
  public constant is an enum's member: when two modules share a closed set
  of words, the module whose domain they are declares it once, `@enum
  versions__LEVEL PATCH MINOR MAJOR`, and the other reads
  `$versions__LEVEL_PATCH` through the import it already has. The spelling
  is `<namespace>__<ENUM>_<MEMBER>`, the enum public by the same rule as a
  function.
- A function's variables, since the POSIX path keeps no locals, are the
  function's full name, then the variable, under a leading double
  underscore: `__testing__metrics__collect__reviews` in the public
  `testing__metrics__collect`, `__testing__metrics__collect__absorb_review__iid`
  in the private one. A variable and a private function can spell the same
  characters; the shell keeps them in separate tables, and the reader tells
  them apart the way the shell does, a `$` in front or a call.
- An entrypoint, an action or a CLI verb, is run rather than imported, so
  its functions carry no namespace: `main`, `parse_args`, `report`, with
  `__<function>__<name>` variables and `ARG_<NAME>` for what the flags set.

The `@` prefix marks the two namespaces that are not modules, the structs
API and the op adaptors, and each is ruled where it is defined.

## Consequences

- A documentation tool splits any name on the double underscore: the
  namespace, the function, and whether the leading mark makes it private.
  The module's own doc is the block above its first definition (OPS-867
  marks it `FILEDOC`).
- The library's public surface is spelled with single underscores today,
  and consumers call it by those names. Renaming it is a breaking change,
  so the sweep lands as one `crit/breaking` release before 1.0.0, with the
  lint in place from the day this is accepted so new code takes the shape
  first.
- A read of a private constant from outside its module is a private reach;
  the sweep turns each into a public function or an argument.
  `__scorecard_gate__CLEAN` read by `actions/testing/report-scorecard` is
  one.
