# 000028 — shellops goes private on the box once the public duo carries a promoted tag

2026-09-10

## Context

shellops is public on the box's GitLab today, so the box is a public face
beside the hosts. OPS-518 makes every source project private once the hosts
serve the public face; for shellops that moment can be named exactly.

## Decision

When the publish action of ADR 000027 lands and the public duo holds its first
promoted tag, shellops on the box turns private. Forgejo's copy is private
already. From then on the public duo is the only public face of shellops.

## Consequences

- Links in the README and the manifest's repository field point at the public
  repository on github.com.
- The other source projects follow OPS-518 on their own chains; this decision
  is shellops's alone.
