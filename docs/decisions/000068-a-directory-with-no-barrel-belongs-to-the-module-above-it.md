# ADR.68: A directory with no barrel belongs to the module above it, and is not a segment of a name

- Status: approved
- Date: 2026-12-01
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/764
- Implementation: OPS-1902

## Context

[ADR.31@shellops](000031-a-function-name-says-its-module-and-its-reach.md)
builds a name's namespace from the module's path, with one segment for
each directory under the library root.
[ADR.45@shellops](000045-a-consumers-own-modules-live-under-scripts-shell-or-src.md)
says a module's barrel is `<home>/<module>/api.sh`.

Neither record says what a directory with no barrel is. The lint treats
it as a module, so it is a segment of every name in it.

A module with many files cannot group them into folders without renaming
them. strata keeps about 75 files of `silt__` verbs in `shell/silt/`,
beside the folders `awk/` and `porcelain/`. Moving the verbs into
`shell/silt/plumbing/` would rename `silt__get` to `silt__plumbing__get`,
and every caller in every repository would change.

## Decision

A directory is a module when it has a barrel, `api.sh`. A directory with
no barrel belongs to the nearest directory above it that has one, and is
not a segment of a name.

```
lib/reports/api.sh              the module reports
lib/reports/formats/table.sh    no barrel in formats/:  reports__table
lib/reports/formats/csv.sh      reports__csv
lib/reports/store/api.sh        the module reports__store
lib/reports/store/read.sh       reports__store__read
```

- A file's namespace is the path of the nearest directory, from its own
  upward, that has a barrel. Each directory in that path is a segment, as
  ADR.31 says.
- A file with no barrel anywhere above it under its library root keeps
  the path of its own directory.
- The rule is the same for a public name, a private name and a
  function's variables. A file inside a module still adds a segment when
  it is a concern of its own, whichever folder of the module it sits in.
- The rule needs no configuration. A directory is a module when a
  repository gives it a barrel.

Not taken: a list of such directories in the lint config, which puts the
fact far from the directory it describes. A mark in the directory's name,
such as a leading `_`, which changes the path every import spells.

## Consequences

- A module can group its files into folders, and no name changes.
- A name that passes the lint today still passes. The namespace of a file
  in a directory with no barrel gets shorter, and the longer name still
  begins with it. So the lint does not report a name that keeps the
  directory as a segment.
- shell-lint implements the rule in the one awk file that the public-name,
  private-name and file-segment checks read the namespace from.
- shellops has 25 files in 17 directories with no barrel, such as
  `lib/testing/frameworks/nextest`. Their names keep the directory today.
  OPS-1903 audits them: each directory gets a barrel, or its names lose
  the segment.
- The naming rule that the agents repository carries says how a
  directory with no barrel is named.
