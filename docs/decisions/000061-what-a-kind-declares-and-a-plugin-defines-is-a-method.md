# ADR.61: What a kind declares and a plugin defines is a method, and role keeps its two other meanings

- Status: approved
- Date: 2026-11-16
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/711
- Implementation: OPS-1253

## Context

A plugin of a kind is a file that defines `@<kind>.<name>()`, and the
functions inside it are what the kind asks of every plugin: a runner's
`@run_selected`, a type's `@is`, a site's `@put`. The library, the
records and every kind's module called those functions roles.

The word already had two other meanings:

- A node of a compiled tree is `{ role, name, payload }`
  ([ADR.9@shellops](000009-engine-compiles-contracts.md)). A kind, a plugin
  and each of a plugin's functions are all nodes, so each of them has a
  role in that sense as well.
- A runner holds one role, and a role names one domain of jobs
  ([ADR.9@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000009-runner-roles/adr.md)).
  The `role/*` labels on a review use the word the same way.

So a plugin's function was a role in one meaning and had a role in
another, and the word said nothing about what the function is.

## Decision

What a kind declares and a plugin defines is a **method**. A kind is an
interface, a plugin implements it, and a method has a signature that the
kind declares
([ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md)).

The word `role` keeps its two other meanings and no others: the role of
a tree node, and the role of a runner or a hat.

## Consequences

- The library, the entry points and the tests say method. A kind's
  module keeps the methods it knows in `__<module>__METHODS`. The type
  kind's methods are in `lib/structs/methods.sh`, and `@type_methods`
  prints them.
- The records written before this one keep the word they were written
  with. Where one of them says role for a plugin's function, read method.
- `interpreter/` keeps the old word, in its names and in the message
  "missing required role(s)", until the directory is removed. shell-lint
  has a test that reads that message.
- A consumer that names its own constant `__<module>__ROLES` is not
  affected: the library takes a kind's methods as an argument and never
  reads the name.
