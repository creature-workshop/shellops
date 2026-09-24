# ADR.42: Rendering is a kind per medium, and a markdown plugin is one flavour with its spec pinned

- Status: approved
- Date: 2026-09-21
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/530
- Implementation: OPS-1212

## Context

A report ([ADR.41@shellops](000041-a-report-is-collect-and-rollup-over-a-store-and-never-prints.md)) hands over blocks and never prints. Three libraries
render rows today, one place each: lib/tui's rows for a terminal, lib/markdown's tab and bullet for a comment,
lib/csv's lines for a file. A `--format` on a report would be a `case`
over them, an arm per medium.

Markdown is the tempting fourth, one plugin for every comment and README.
CommonMark has no tables. GitLab and GitHub take pipe tables and inline
HTML, and Linear strips the HTML. A `#12` reference autolinks on a forge and is text elsewhere. A
file in a mirrored repository renders on three forges at once and may use
only what they agree on. Markdown written for nowhere in particular is
wrong somewhere.

## Decision

A renderer is a plugin of kind render, `<medium>.render.op.sh` declaring
`@render.<medium>()`, pure block methods with signatures on the kind
([ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md)):

```
heading     a heading at a depth
paragraph   prose
table       columns and rows of flat structs
spec        the specification rendered to and its version, or the date the
            behaviour was verified for a flavour that publishes none
```

A plugin that leaves a method out fails at load. A medium with no place for a
block, csv for a heading, renders nothing.

There is no `@render.markdown`. A markdown plugin is one flavour with its
spec pinned in the spec method: `commonmark`, `gfm`, `glfm`, `linear`, and the
intersection of the three forge renderers. A flavour is named
because its oracle is the host's renderer: a plugin's golden test posts its output to the host's render endpoint and asserts on the HTML that
comes back, so a drift in the renderer fails
the test here, not in a comment nobody reads. Linear has no such endpoint; its test posts
a comment and reads it back.

Beside the flavours stand `tty` and `csv`, lifted from the three libraries,
`png` when a report needs it, and `pdf`, which `action render` makes from a
document today. Rendering is blocks into a medium whatever produced the
blocks, a rollup or a document's prose read by lib/markdown, so
`action render` is a renderer of this kind.

## Consequences

- OPS-1212 builds the kind with `tty`; the flavours, the oracle harness
  (OPS-1216, OPS-1219 to OPS-1221) and `csv` (OPS-1217) follow, one plugin each.
- lib/tui, lib/markdown and lib/csv keep no table rendering once the plugins
  lift it (OPS-1222), and lib/markdown's reader names the flavour it
  parses.
- The report runner's `--format` takes a plugin's id, `tty` by
  default, until a destination names the flavour ([ADR.43@shellops](000043-medium-is-not-destination-a-destination-declares-the-flavour-of-its-body-and-the-media-it-carries.md)).
- A flavour test that reaches a host is a network step, yellow when the host
  is away
  ([ADR.10@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000010-checks-report-failures/adr.md));
  a difference in the HTML is red.
- A new place to post a report is a flavour plugin and its oracle, never an
  `if` in a report.
- `action render` becomes the kind's CLI surface: its sources are read to
  blocks and `pdf` is a plugin (OPS-1252).
