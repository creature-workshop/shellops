# 000030 — A merged review's record is read off its head pipeline

2026-09-15

## Context

A run's record outlives its job only as that job's artifact, and a fresh
checkout holds none. So the scorecard job fills the metrics directory from
other pipelines before it scores, which raises which pipelines:
every pipeline a review ran, only its last, the target branch's, or all of
them together.

The records answer one question: whether the selection a review merged
with would have caught what its full suite caught. A review's earlier
pipelines tested trees that never merged. The target branch's pipelines run
no selection: the impacted, escapes and rollout jobs run on review pipelines
alone. A pipeline that was canceled or timed out reached no verdict.

## Decision

The collector reads one pipeline per merged review: the head pipeline of
each review merged into the branch inside the window, thirty days by
default, `--since` for another start. The head pipeline is the one that ran
on the tree that merged. From it the collector reads the escape check's
archive, whose copy of the record carries the verdict, and the impacted
job's archive only when the check kept none.

Nothing else is read: not a review's earlier pipelines, not pipelines on the
branch itself, not reviews merged before the window. A review whose
pipeline or archive cannot be read is skipped, counted and named in the
log, never guessed at.

The pipeline's own run is not among them: the scorecard job needs nothing
and starts beside the impacted job, so the record of this pipeline is read
by the next merged review's collection, verdict on it by then.

```
  a review's pipeline                                   a later review's pipeline
  ┌──────────────────┐ record   ┌──────────────────┐    ┌───────────────────────┐
  │ testing/impacted │ ───────▶ │ testing/escapes  │    │ testing/scorecard     │
  │ runs the         │ artifact │ joins the junit  │    │ collect-records reads │
  │ selection, writes│          │ reports against  │    │ the head pipeline of  │
  │ the record       │          │ the record, puts │ ─▶ │ each review merged in │
  └──────────────────┘          │ the verdict on   │    │ the window: escapes   │
          ▲ needs               │ it, keeps it     │    │ archive, else impacted│
  ┌──────────────────┐ junit    └──────────────────┘    │ then scores: mapping  │
  │ shell/test       │ ───────▶ needs                   │ gate, rollup and      │
  │ rust/test        │                                  │ clean streak          │
  └──────────────────┘                                  └───────────────────────┘
```

## Consequences

- The rollout block holds at most one record per merged review, and the
  clean streak reads across merges in the order they started.
- A review merged off a canceled or timed-out pipeline contributes a record
  without a verdict, or none; either way it neither extends nor breaks the
  streak, and the block counts the narrowed and inert runs without a
  verdict apart.
- A rebase after the head pipeline changes the merged tree, not the
  selection or the verdict, so the record stands for the merge.
- Records reach back as far as the artifacts do, a rolling year; the window
  is a choice, and a longer rollup passes `--since`.
