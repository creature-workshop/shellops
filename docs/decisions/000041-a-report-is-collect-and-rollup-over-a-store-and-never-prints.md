# ADR.41: A report is collect and rollup over a store, and never prints

- Status: approved
- Date: 2026-09-21
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/530
- Implementation: OPS-1215

## Context

`action profile report` measures forks, prints a table through lib/tui and
keeps a managed comment on the review. The Monday routine wants ticket churn
from Linear (OPS-1198) and gets it from hand-written GraphQL. Each reads,
shapes and prints in one function, so none is tested without the network or
printed anywhere else.

[ADR.10@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000010-checks-report-failures/adr.md)
already names reporting's steps, collect, audit, roll up, publish and
escalate, a pure step reading and writing a store and a network step
non-critical; nothing in shellops holds a report to that shape.

## Decision

A report is a plugin of kind report, `<name>.report.op.sh` declaring
`@report.<name>()`, with methods over a store and their signatures on the
kind ([ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md)):

```
collect    window in, records out to the store; the only network step
rollup     store in, blocks out; pure, so the same store gives the same blocks
audit      optional, pure: what the store was expected to hold and lacks
```

A plugin declares its records' shape as a schema beside it, the report's
input; audit and the fixture are checked against it, and a change to it is
a version on the fixture. The output is declared once, by the render kind:
blocks ([ADR.42@shellops](000042-rendering-is-a-kind-per-medium-and-a-markdown-plugin-is-one-flavour.md)), heading, paragraph and table of flat structs, the same
for every report. Most reports are one table; churn is a heading and a
table per team. A report never prints: the runner hands its blocks to a
render plugin, so one rollup goes to terminal, comment and file
unchanged.

The runner, `action report <name>`, takes a window and runs collect then
rollup, or a recorded store and rollup alone. That second path is the test:
a fixture is a recorded store, and a test asserts on blocks, never on a
source. The blocks are dated and the same every run, so two runs diff.

A collect whose source it cannot reach is yellow, as [ADR.10@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000010-checks-report-failures/adr.md) has every
network step: the run warns, publishes nothing, is safe to rerun. It is
never a failed run: nothing waits on a report, and a red job for a tracker
being away alarms for a fault not the report's. Rollup, pure, can only be
wrong about a number, and reruns over the store.

## Consequences

- OPS-1215 builds the kind and the runner; a plugin missing collect or
  rollup fails at load naming the plugin.
- Churn (OPS-1198) is the first report and forks (OPS-1211) the second:
  `action profile report` becomes a collect over the profile kind and a
  rollup of the comparison, its comment a destination ([ADR.43@shellops](000043-medium-is-not-destination-a-destination-declares-the-flavour-of-its-body-and-the-media-it-carries.md)).
- OPS-1158's roll-up over [ADR.10@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000010-checks-report-failures/adr.md)'s failure records lands here; its
  kept daily rollup is the runner's store, dated.
- A collect's Linear reads are one function and one GraphQL file each
  (OPS-1214), the unit the tracker kind (OPS-881) re-homes.
- Publish and escalate are not a report's methods: where a rendering goes is
  a destination ([ADR.43@shellops](000043-medium-is-not-destination-a-destination-declares-the-flavour-of-its-body-and-the-media-it-carries.md)); what a number over a threshold opens is later.
