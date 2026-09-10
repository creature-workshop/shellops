# 000012 — A contract function's body is carried verbatim, with provenance

Status: proposed · 2026-09-09

## Context

ADR 000009 lowers a structural contract into the IR: a `kind` node, a
`plugin` node named by id, and one OPX role per contract function. What the
role's payload holds for the function's body is the remaining question. The
bodies are shell, and the engine parses `.ops`, not shell; teaching it bash
would be a second compiler for no gain, since the emitter writes shell back
out.

The IR already answers a neighbouring question: how to carry source it does
not interpret. A `source` entry names an origin (`user`, `package`,
`operation`), a path, a digest and, when allowed, the content; a `source`
link on any node points at its sourcemap entry, so a diagnostic raised from
an emitted script names the original file and line.

## Decision

A contract function's body is a `body` leaf holding the shell text verbatim,
paired with a `source` link to a sourcemap entry of origin `operation`
carrying the plugin file's path, the function's span and the file's digest.
The engine reads no bash: it copies the body through and keeps its
provenance. The emitter writes the body under the flat name the kind
declares, and `opx_error` diagnostics from that function name the `.op.sh`
line the body came from.

What a body needs is not read from the body. A plugin's dependencies are
the `import` lines at the top of its file, lowered to `import` roles on the
plugin node, the same role a `@use` lowers to; a consumer that follows
dependencies follows those and never inspects a body.

Two more things ride with a body. Its doc block, the heredoc above the
function, is a `doc` leaf on the same role, so the lowered tree describes
every plugin without a file read and help text comes from it. And a plugin
file's other top-level content, the helpers and constants its roles call
that are not roles themselves, is carried the same way: a `function` node
named for each helper and a `preamble` node for the rest, each a verbatim
body with its own `source` link, on the plugin node beside the roles. The
emitter writes them ahead of the roles under their own names, so a compiled
plugin is whole.

## Consequences

- The engine gains no shell parser; the body leaf is opaque text and stays
  so.
- A change inside a body changes the file's digest, so cache freshness and
  drift checks see it without understanding it.
- Anything a body reaches that its file does not import is a runtime
  failure, as it is today; making that a compile-time diagnostic would mean
  reading bodies, which this decision declines.
- Tree-shaking (OPS-623) can follow `import` roles per plugin, and inlines
  bodies as the opaque text they are.
- What a role takes, returns and may raise is not read from its body or its
  doc: ADR 000014 declares it on the kind.
- A plugin file is bash by convention, the one exception to the POSIX rule,
  so a compiled kind is as POSIX as its bodies. Carrying a dialect marker,
  and what the emitter does with one, is a decision for when a POSIX-only
  consumer of compiled output exists.
