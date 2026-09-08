# 000007 — A tool's version lives in ops.lock alone

Status: accepted · 2026-09-08

## Context

A tool reaches a runner through `ops.lock`: the entry pins a version and
`cli/install` hands it to the tool's installer under `plugins/tools/`. A
library that also carries a default version for the same tool is a second
pin, and two pins drift: a bump in the lockfile leaves the library's default
behind, and a caller that reaches the library without going through the
installer installs the stale one.

## Decision

`ops.lock` is the only place a tool's version is written. A library that
installs a tool takes the version as a parameter and fails when none is
given; the installer supplies it from the lockfile. No library, action or
CLI carries a default version for a tool.

## Consequences

- `lib/tectonic` takes its version from the installer and refuses an empty
  one.
- A library that still carries a default is a violator and moves under its
  own ticket; `lib/zigbuild`'s zig version is the one standing today.
- A consumer that wants another version changes its own `ops.lock`, never a
  library constant.
