# .ops

What shellops manages in this checkout (ADR 000011). One file here is
tracked, and it is generated: do not edit it, and do not delete it by hand.

- `@` is the compiled bundle: the lowered type plugins under `lib/`, every
  library module's tree, and the seed this checkout's OPX ids are drawn
  from (ADR 000035), as one compressed POSIX shell program (ADR 000034).
  `ops compile` writes it, the pre-commit hook writes and stages it on
  every commit, and CI fails when it is missing or differs from what `lib/`
  compiles to. If it is gone, `git checkout -- .ops/@` restores it. `ops
  compile` rebuilds the plugins and the trees from `lib/`, but mints a new
  seed, which changes every OPX id, so restore it from git when you can.
- `__unp@cked__/` is what `@` unpacks to, laid down by the first shell to
  find it missing or older than `@`. It is ignored; delete it freely.
- `cache/` and `testing-metrics/` are the tooling cache and the per-run test
  records. Both are ignored.
