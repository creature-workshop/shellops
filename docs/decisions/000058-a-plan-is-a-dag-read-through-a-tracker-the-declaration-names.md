# ADR.58: A plan is a DAG read as one across every tracker the declaration names, and tracker is a kind with a plugin per tracker

- Status: approved
- Date: 2026-11-06
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/673
- Implementation: SHOP-51

## Context

The vision names ticketing as a stage of the lifecycle, and shellops read
Linear only for references in prose and an intake's labels. The
creature-workshop Hermes plugin needs a project's plan as a graph, tickets
with the edges that say which blocks which under their milestones, so a
pane can draw it and an agent can move it. Linear, GitHub and a plain file
each keep that graph in their own shape, and an organisation keeps more
than one: an internal and a public one, or old and new across a migration. [ADR.3@shellops](000003-adaptor-registry.md) makes
such a surface a registry of adaptors, and
[ADR.4@shellops](000004-selection-sources.md) has the manifest select every
adaptor that applies.

## Decision

A plan is a DAG: the tracker's own states, each of one of six types
(backlog, todo, in_progress, in_review, done, cancelled), milestones in
lane order, tickets each with a key, a title, a state, an estimate, a
priority, an assignee and a milestone, and edges from blocker to blocked by
key; its shape is `lib/tracker/plan.schema.json`. A tracker's
plan is cut from its whole graph by a scope, {name, kind, org, key,
project}. The repository declares its scopes as the `trackers` list of its
manifest declaration, and without one gets a scope for its `linear-team`
and one for a plan file at `.ops/data/plan.yaml`.

`tracker` is a kind in the sense of `lib/kinds`: a plugin
`<name>.tracker.op.sh` with the roles `plan`, `states`, `tickets`,
`ticket`, `update`, `link`, `unlink`, `create` and `delete`, each taking
the scope first. The repository's plan is the union
over its scopes, each ticket carrying its tracker's name. A tracker records
only its own edges, so an edge between trackers is a "Blocked by <key>" or
"Blocks <key>" line in a ticket's description, the key prefixed with its
tracker's name and a colon when the key alone could be read two ways. The
union reads those lines, drops a stub another declared tracker holds, and
keeps one no tracker holds. `ops plan` is the command over the kind.

## Consequences

- A reader of a plan is written once against the schema, never against a
  tracker's API, and sees one graph however many trackers hold it.
- A dependency that spans trackers lives in prose, so it survives a tracker
  with no relations of its own, and a migration reads old and new as one
  plan until the old is undeclared.
- A cycle, the time box a tracker may have, joins the plan as an optional
  field when its first reader needs it.
