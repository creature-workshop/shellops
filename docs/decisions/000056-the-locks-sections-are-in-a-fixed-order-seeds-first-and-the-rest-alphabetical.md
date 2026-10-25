# ADR.56: The lock's sections are in a fixed order, seeds first and the rest alphabetical

- Status: approved
- Date: 2026-10-11
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/643
- Implementation: OPS-1600

## Context

The lock, `.ops/lock`, is the one derived file a repository tracks
([ADR.49@shellops](000049-ops-config-is-what-a-project-declares-and-ops-lock-is-what-the-resolver-derives.md)).
Every top-level key is a section, written by the resolver that derives it.
A writer reads the whole lock, changes one section and writes the whole
back, so the sections come out in whatever order the writer gave them.
Without a rule, two writers that set the same sections produce different
files, and a diff shows sections moving that nobody changed.

The boot reads the seeds by walking the file's nesting in awk before the
structs library loads
([ADR.35@shellops](000035-an-owners-opx-ids-are-drawn-from-a-seed-its-bundle-carries.md)).
That reader finds a key wherever it sits. It needs one member per line, not
an order.

## Decision

A lock is written with its sections in one fixed order: `seeds` first when
the lock has them, then every other section in alphabetical order. Every
writer goes through the one function that puts a lock in this order, so two
writes of the same content produce the same bytes, and a rewrite that
changes nothing shows no diff.

The seeds lead because they are the project's identity, the pair its
Strata ids are drawn from, and because they are small, so they read as a
header for the file. No reader depends on where a section sits, and none
may come to: the order is for the file in git and for the person reading
it.

## Consequences

- A lock written before this rule reads back with the same content, and
  its sections reorder on the first write after it, once.
- A new section takes its alphabetical place. The writer does not change.
- `lib/self/lock/api.sh` owns the file's shape and no section's content; a
  section is its resolver's own.
