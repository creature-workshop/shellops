# .ops

What shellops manages in this checkout (ADR 000011). Two files here are
tracked: do not edit them by hand.

- `boot` is the checkout's boot (ADR 000047): the seeds its Strata LIDs are
  drawn from, the doc seed and the line seed that are its corpus's identity
  (ADR.11@strata), and the hand-off that boots shellops. A fresh clone runs
  `./.ops/boot` once. In a consumer, `init` writes it from
  `lib/self/boot.template.sh` and rewrites it only when its shape changes,
  keeping the seeds; a lost seed changes every id, so restore the file from
  git rather than mint anew.
- `@` is the compiled bundle: the lowered type plugins under `lib/`, every
  library module's tree, and a copy of the seed, as one compressed POSIX
  shell program (ADR 000038). `ops compile` writes it, the pre-commit hook
  writes and stages it on every commit, and CI fails when it is missing or
  differs from what `lib/` compiles to. If it is gone, `git checkout --
  .ops/@` restores it.
- `__unp@cked__/` is what `@` unpacks to, laid down by the first shell to
  find it missing or older than `@`. It is ignored; delete it freely.
- `cache/` and `testing-metrics/` are the tooling cache and the per-run test
  records. Both are ignored.
