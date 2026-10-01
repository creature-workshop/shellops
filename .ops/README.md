# .ops

What shellops manages in this checkout (ADR 000011). The declarations under
`config/` and the Terraform under `infra/` are written by hand; `boot` and
`lock` are tracked and generated: do not edit them by hand.

- `config/` holds what this repository declares (ADR 000049): its manifest,
  its ecosystems, the tools it runs and its lint configuration, each a YAML
  file a person writes.
- `lock` is what the resolver derives from the declarations (ADR 000049):
  the seeds, the release record the release job writes, and every tool at
  the version `ops install` resolved. Tracked, and never edited by hand.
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
- `infra/` is the project's infrastructure as Terraform: the merge gate and
  the pipeline schedules, planned and applied by `ops infra` against the
  state GitLab manages for the project. Hand-written and tracked; what
  terraform init writes beside it, `infra/.terraform/`, is ignored.
- `cache/` and `testing-metrics/` are the tooling cache, the compiled trees
  beside it, and the per-run test records. All are ignored.
