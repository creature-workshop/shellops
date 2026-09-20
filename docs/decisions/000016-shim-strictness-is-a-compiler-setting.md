# 000016 — Shim strictness is a compiler setting: warn open at the desk, fail closed in CI

2026-09-09

## Context

ADR 000015 keeps the shim as the shape of a module the engine does not
know, and asks that once the library has moved across, every shim say why
it is one. That leaves the compile step a choice each time it meets a
module it would shim without a reason: emit the shim and say so, or refuse.
Neither is right everywhere. At a developer's desk a refusal stops a new
module from being written at all; in CI a warning is a leftover that lands.

## Decision

Shim strictness is a setting on the compile step, with two values and a
default per context. Under `warn`, an unmarked shim is emitted and reported
on stderr with the module's path; the compile succeeds. Under `fail`, an
unmarked shim is a diagnostic from `engine/errors` naming the module, and
the compile fails before writing anything. A marked shim (ADR 000015) is
accepted under both, and reported under `fail` by module and reason.

The marker is not a third setting. It is a declaration in the module,
`# shim: <why>`, one line of reason in the author's own words, reviewed in
the diff like any other line; a marker with no reason is no marker. It
names nothing outside the repository: shellops is used by people with no
tracker, and a reason is enough to be reviewed. The setting says where the
compile runs, the marker says what the module is, and the two axes never
substitute for each other: a developer cannot make CI accept an unmarked
shim, and CI cannot refuse a decision a reviewer approved.

The pre-commit hook runs the compile under `warn`, so a module can exist
before its kind does and the commit carries the warning in its output. CI's
drift check runs under `fail`, so nothing unmarked reaches the default
branch. The setting is explicit on the command line in both places; the
compile has no ambient default, since a default reads differently to the
person running it than to the pipeline.

During the move (ADR 000013's first phase), unmarked shims are the normal
state of the library and both contexts run under `warn`; the flip to `fail`
in CI is the same flip ADR 000015 describes, made in one place.

## Consequences

- `ops compile --shims=warn|fail`, required; the hook and the CI template
  each pass theirs.
- A developer sees every unmarked shim on every commit, which is the nudge
  to mark or compile it; CI sees none, or fails.
- A marker is the only way to keep a shim past CI, so the set of
  deliberate shims is always the set of marked ones, each with its reason;
  the CI report under `fail` is that list, which is what a maintainer reads
  to see what is still an experiment.

## Amended 2026-09-18

ADR 000038 withdraws the shim and with it the `# shim: <reason>` marker and
`--shims=warn|fail`; `ops compile` has no strictness setting. The question
this ADR settled returns with OPS-1033, once a module can be marked an
experiment again.
