# .ops

What shellops manages in this checkout (ADR 000011). One file here is
tracked, and it is generated: do not edit it, and do not delete it by hand.

- `@` is the compiled bundle: the lowered type plugins under `lib/`, as one
  compressed POSIX shell program (ADR 000034). `ops compile` writes it, the
  pre-commit hook writes and stages it on every commit, and CI fails when it
  is missing or differs from what `lib/` compiles to. If it is gone,
  `git checkout -- .ops/@` restores it and `ops compile` rebuilds it from
  `lib/`; nothing is lost either way, since `lib/` is the source of truth.
- `__unp@cked__/` is what `@` unpacks to, laid down by the first shell to
  find it missing or older than `@`. It is ignored; delete it freely.
- `cache/` and `testing-metrics/` are the tooling cache and the per-run test
  records. Both are ignored.
