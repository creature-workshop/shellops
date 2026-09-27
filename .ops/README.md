# .ops

What shellops manages in this checkout (ADR 000011). One file here is
tracked, and it is generated: do not edit it by hand.

- `boot` is the checkout's boot (ADR 000047): the seeds its Strata LIDs are
  drawn from, the doc seed and the line seed that are its corpus's identity
  (ADR.11@strata), and the hand-off that boots shellops. A fresh clone runs
  `./.ops/boot` once. In a consumer, `init` writes it from
  `lib/self/boot.template.sh` and rewrites it only when its shape changes,
  keeping the seeds; a lost seed changes every id, so restore the file from
  git rather than mint anew.
- `__compiled__` is the compiled tree: the lowered type plugins under `lib/`
  and every library module's tree, derived from the sources and never
  tracked (ADR 000047). It is a link into `cache/compiled/`, one entry per
  key over the sources' index entries; `.envrc` lays it down when the key
  changes, about three seconds, and `ops compile` writes it by hand. It is
  ignored; delete it freely.
- `reference/` is what `ops docs` renders from the tree: one page per
  library module, not tracked; the trunk's pipeline renders and keeps it
  after every landing (ADR 000047).
- `cache/` and `testing-metrics/` are the tooling cache, the compiled trees
  beside it, and the per-run test records. All are ignored.
