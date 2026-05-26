# DEPRECATED — Forgejo workflows are no longer canonical CI

These Forgejo Actions workflows are **deprecated**. The canonical
CI for this repo is now `.gitlab-ci.yml` (and the shellops-shipped
templates under [`../../.gitlab-ci/`](../../.gitlab-ci)). The
Forgejo runner services in `server/docker-compose.yaml` are
stopped, so nothing here executes on push.

## Why these files are still in the tree

They are kept as living documentation of the prior portable
shellops API surface, since the cross-forge portability claim
(`SHELLOPS_FORGE=forgejo` and `=gitlab` reach the same `cli/` and
`actions/` entrypoints) is the whole point of the GitLab migration
and the conversion was structured as a smoke-test of that claim.

Treat the YAML in this directory as a reference implementation,
not a live workflow. Changes to CI go in `.gitlab-ci/` (canonical)
and may or may not be ported here.

## Vendored copies

`shellops` ships these templates into consumer repos under
`shell/.ops/.forgejo/workflows/`. Those vendored copies inherit
this deprecation: they ship from this directory and have the same
status. Each vendored copy carries its own short `DEPRECATED.md`
marker so a workspace-wide grep for the file name catches them.

## Restoring Forgejo CI (rollback)

If the GitLab migration is rolled back, the runbook in
[`server/docs/cutover.md`](../../../server/docs/cutover.md) §4
documents how to re-enable the Forgejo runners. The workflows here
do not need to change; uncomment the runner services in
`server/docker-compose.yaml` and the next push will pick them up.

## Final-state plan

When shellops cross-forge portability is considered fully proven
(the migration plan suggests "no Forgejo CI for one quarter
without incident"), revisit whether to delete this directory and
its sibling `DEPRECATED.md` files in tree. Until then they stay.

See [`server/docs/cutover.md`](../../../server/docs/cutover.md) for
the full cutover and decommission runbook.
