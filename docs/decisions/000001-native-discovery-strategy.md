# 000001 — Native discovery: the framework enumerates its own tests

Status: accepted · 2026-09-01

## Context

TIA maps impacted areas to test files through discovery strategies. The
taxonomy (OPS-270) is: `default` as the only universal strategy — not a
mechanism but an indirection, expanding to whatever the runner declares in
its own `suite_defaults.discovery` — plus a resolver-owned common pool
(`sibling`, `filename`) runners opt into, `embedded` reserved, and
runner-specific strategies such as cargo's package-based `crate`.

    "default" (universal; an indirection, never a mechanism)
        |
        | expands to the runner's suite_defaults.discovery
        v
    +--------+---------------------+--------------------------------+
    | runner | default expands to  | mechanism implemented by       |
    +--------+---------------------+--------------------------------+
    | bats   | sibling, filename   | resolver (glob match, pure jq) |
    | cargo  | crate               | runner (Cargo.toml walk)       |
    +--------+---------------------+--------------------------------+

Every strategy in that taxonomy answers "what is a test file?" from the
repo's shape — globs, stems, ownership — with no framework executed at
planning time.

Framework-owned enumeration — asking the framework itself which files it
would run — was never in that taxonomy. It was not considered and rejected;
it was never proposed, because neither founding runner could afford it:
bats has no list mode at all, and cargo's `--list` compiles the workspace
first. A glob mirror was the only affordable answer, and it carries the
standing cost that the mirror can drift from the framework's real include
rules — a test the framework runs but TIA never selects is an escape by
construction.

vitest (the first JS runner, shellops!196) changes the economics:
`vitest list --filesOnly` is a cheap, exact, config-driven enumeration.

## Decision

A common `native` discovery strategy: the framework's own definition of its
test set answers "what is a test?", and TIA adds only "whose is it?". How a
runner obtains that definition is its own business — executing a list
command (vitest, keyed by area coverage through the resolver-owned
`testing_files_by_area`) or reading the framework's metadata (cargo, whose
test set is its package structure, walked from the tracked Cargo.tomls
because executing cargo is not cheap).

The axis that matters is who defines the test set. `native` means the
framework does; `sibling`/`filename` mean the repo's layout conventions do.
The second kind is not a lesser fallback everywhere: bats has no config and
no opinion — it runs whatever files it is handed — so for bats the repo
convention is the only possible truth. That is why `native` is common
rather than universal.

An empty answer is still an answer. A native enumeration that returns no
files means "this suite has no tests", and dispatch treats a selection that
derives nothing as a loud failure, never a silent pass. Having no opinion
is different — the absence of an answer, not an empty one — and it is
spelled by not opting into `native` at all (the `<id>_strategies`
declaration), never by returning the empty set. That is why bats does not
ship a native returning []: it would make "I cannot know" indistinguishable
from "there are none".

Under that model cargo's `crate` was always a native implementation wearing
a bespoke name, so this decision also renames it: `crate` is consolidated
into `native`. No manifest ever wrote `crate` explicitly (it flowed only
through cargo's defaults), so nothing migrates.

    vitest config --- vitest list --filesOnly --->  [test files]
                                                         |
    testmap areas {name: [paths]} ---------------+       |
                                                 v       v
                                          testing_files_by_area
                                             (resolver-owned)
                                                     |
                                                     v
                                          {area: [test files]}
                                       (what selection dispatches)

vitest ships `native` as its only strategy and its default, so a bare
vitest suite's `default` expands to `["native"]`. The two relate as
rectangle to square, not as synonyms: `default` names an indirection to
the runner's declared conventions (for bats it expands to
sibling/filename), `native` names the framework-defined kind — for vitest
the rectangle happens to be the square. vitest's suite schema drops the mirror
entirely — `runner` and `project_dir` are the whole surface. Any framework
with cheap enumeration adopts the same primitive by wiring its lister into
an `<id>_discover` role.

In the Context table's terms, the decision renames cargo's row to what it
always was and adds the first row that executes the framework:

    +--------+---------------------+--------------------------------+
    | cargo  | native (was crate)  | runner (Cargo.toml walk)       |
    | vitest | native              | runner (asks the framework)    |
    +--------+---------------------+--------------------------------+

## Consequences

- The framework's config is the single answer to what counts as a test, so
  TIA cannot drift from it; upstream include-rule changes arrive through the
  dependency, not this repo's MR queue.
- Planning (`ops test plan`, the scorecard) executes the framework for a
  native implementation that shells out (vitest), so the toolchain must be
  installed wherever planning runs. Metadata-walk implementations (cargo)
  and the glob strategies (bats) stay toolchain-free.
- The discover contract passes (strategy, paths, globs, excludes) but not
  the suite config, so native discovery asks the repo root's framework. A
  below-root app (`project_dir` other than ".") runs its tests but discovers
  nothing and fails loudly — never silently under-tests. OPS-436 widens the
  contract.
- The target shape is for `default` to mean `native` almost everywhere: a
  runner whose framework grows a cheap enumeration command moves its
  default to `native`, and the glob strategies remain the deliberate,
  toolchain-free exception rather than the norm.
- The insight `shellops/native-discovery-strategy-origin` points here.
