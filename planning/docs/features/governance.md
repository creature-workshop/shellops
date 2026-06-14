# Governance: enforce mode and the audit record

Design record for how `.ops` governs **privileged, irreversible, or sensitive
operations** — deploys, database wipes, releases — so they don't happen by
accident, at the wrong time, or without a record.

Most of the substrate already exists: pipeline safety markers
([pipeline-markers](pipeline-markers.md)) + `--allow-X` gating + transitive
propagation + skip; `@secret` routing/masking/redaction
([secret-handling](../strategies/secret-handling.md)); `@error` + `--json` +
`--explain` ([error-handling](error-handling.md)); source and flag provenance;
and the IR `policy`/`window` decorator seed
([dependency-and-safety](../ir/dependency-and-safety.md)). This doc specs the two
highest-leverage **additions**; the rest of the governance surface is tracked as
tickets (see *Deferred*).

> **Status (2026-06-14).** Forward design. Two pieces specced here — **enforce
> mode** and the **audit record**. Not implemented; not in the OPS-228 slice.
> Guiding constraint: governance must stay light and reuse existing mechanisms —
> no daemon, no identity/RBAC system, no policy mini-language.

## 1. The problem: the existing gates are fail-*open*

Today, a gated `remote`/`dangerous` op without its `--allow-remote` /
`--allow-dangerous` opt-in resolves `__SKIPPED__` and the pipeline **continues**.
That is exactly right when a developer is poking around locally. It is exactly
wrong when a **robot runs the pipeline unattended** (CI): silently skipping a
privileged step and reporting success is the hazard governance exists to prevent.

So the gap is not new gates — it's a way to say *"in the serious context, a
skipped privileged step is a failure, not a shrug."*

## 2. Enforce mode `--enforce` / `OPS_ENFORCE=1` *(the keystone)*

One mode bit flips the existing substrate from fail-open to fail-closed:

| | Default (interactive) | Under `--enforce` (CI) |
| --- | --- | --- |
| Gated op without its `--allow-X` | resolves `__SKIPPED__`, pipeline continues (today's behavior) | **hard non-zero exit** (`@error` key `enforced-skip`) |
| `deprecated` call site | compile **warning** | promoted to **error** |
| `require` / `window` violation (deferred) | advisory | hard block |

Same markers, same emitted artifact — **skip interactively, block in CI.** That
single dual-default turns what shellops already has into reliable governance, and
every later primitive (`require`/`ensure`, `window`, `gate`) keys off this same
bit for its block-vs-advisory behavior.

**Honest scope.** `--allow-X` is a **privilege bit / deterrent**, not an
object-capability — environment is ambient and forgeable, so a hostile caller is
not *contained* by it. It documents intent and prevents accidents; it is not an
auth system. Enforce mode does **not** add identity, roles, or RBAC. What it adds
is a guarantee that *unauthorized privileged work cannot pass silently*, plus a
record (§3) of which `--allow-*` were active.

## 3. The audit record *(the sink)*

Every run appends **one flat NDJSON line** to an audit log — a durable receipt of
what the run did. It **reuses `@error` verbatim**; it invents no parallel
findings taxonomy.

```json
{ "run_id": "01J...", "parent_run_id": null,
  "op": "deploy",
  "actor": "ci:gitlab/jobs/991",
  "source": { "commit": "a1b2c3d", "digest": "sha256:..." },
  "args": { "VERSION": "1.4.0", "DATACENTER": "production",
            "DEPLOY_TOKEN": "<secret:DEPLOY_TOKEN>" },
  "started_at": "2026-06-14T09:12:03Z", "ended_at": "2026-06-14T09:12:41Z",
  "caps": ["allow-remote", "allow-dangerous", "enforce"],
  "status": "ok", "exit_code": 0,
  "prev": "sha256:<hash-of-previous-line>" }
```

- **Fields:** `run_id`, `parent_run_id`, `op`, `args` (redaction-aware), `actor`
  (a user or CI principal), `source` (tty host or CI job URL + commit sha +
  source-map digest), `started_at`/`ended_at` (ISO-8601 UTC), `status`
  (`ok`/`fail`/`skipped`), `exit_code`, `caps` (the active `--allow-*` /
  `--enforce`), and on failure `error` = the existing `@error` object embedded
  verbatim. Gate/window decisions (deferred) attach here too.
- **One serializer, two renderers:** always append the NDJSON line; at a tty also
  print a one-line human summary (the same struct, projected).
- **Redaction is a property of the channel.** The structured channel (`--json`
  and this audit log) **always** redacts secrets to `<secret:VAR_NAME>` — the
  same rule error context already follows
  ([secret-handling](../strategies/secret-handling.md):40). A run record can
  therefore never leak the credential it gated on. (The `--json` × `--show-secrets`
  edge is closed in [OPS-279](https://linear.app/grand-cluster-city/issue/OPS-279).)
- **Optional tamper-evidence:** `prev = sha256(previous_line)` gives pure-POSIX
  append-only integrity with zero infrastructure. DSSE signing / transparency
  logs stay opt-in for regulated shops, never the default.
- This also closes the **runtime-provenance** gap: build provenance already
  exists via source maps; the run record references it (`source.digest`).

## 4. Worked example

The two pieces here, plus the deferred primitives, compose into one readable file:

```ops
env = { @semver VERSION  @enum.datacenter DATACENTER  @secret DEPLOY_TOKEN }

## Only deploy in weekday business hours; deny weekends. ##   (OPS-277)
window deploy after 09:00 before 17:00 deny [sat sun]

remote dangerous main @deploy needs [$VERSION $DATACENTER] {
  require git.is-clean()      : "working tree must be clean before deploy"   ## OPS-276
  require ci.green($VERSION)  : "CI must be green for this version"

  gate "deploy {$VERSION} to {$DATACENTER}" approvers=[alice bob] min=1 {     ## OPS-278
    when-headless = auto: ci.signed-off($VERSION)
    infra.deploy(datacenter: $DATACENTER, version: $VERSION, token: $DEPLOY_TOKEN)
  }

  ensure infra.health($DATACENTER) : "datacenter must be green post-deploy"   ## OPS-276
}
```

Run shapes (one artifact, dual mode):

```
./ops deploy                       # tty: gates prompt; gated work skips if not allowed
./ops deploy --enforce \           # CI: a skipped privileged step is a HARD failure
  --allow-remote --allow-dangerous
./ops deploy --check               # plan mode (OPS-276): evaluate require/window, skip the deploy
```

Every run appends one audit line; failures embed the `@error` verbatim.

## Deferred (tracked)

These are the rest of the governance surface — each reuses the enforce bit and
the audit record specced above. Filed so this doc stays the two-piece keystone:

| Ticket | Adds |
| --- | --- |
| [OPS-276](https://linear.app/grand-cluster-city/issue/OPS-276) | `require`/`ensure` assertions + `--check` plan mode |
| [OPS-277](https://linear.app/grand-cluster-city/issue/OPS-277) | `window` change/freeze windows (surfaces the IR `policy`/`window` seed) |
| [OPS-278](https://linear.app/grand-cluster-city/issue/OPS-278) | `gate` human approval block (scope tightly — the one piece that can balloon) |
| [OPS-279](https://linear.app/grand-cluster-city/issue/OPS-279) | `--json` × `--show-secrets`: structured channel always redacts |

## Over-engineering guardrails

The disciplined version of the whole governance surface reuses four existing
mechanisms (the `with`-block guard shape, the IR `policy` decorator, the
safety-marker + skip model, and `@error`/`--json`) and adds **one flag**
(`--enforce`), **one record shape** (this audit line), and the deferred
primitives. Anything past that is the smell:

- **No control plane.** A compile-to-POSIX run has no daemon — there is nothing
  to "block and wait for approval" against. The `gate` `queue` outcome means
  *append a request record and exit*, never *block for 30 days*.
- **No identity/RBAC.** Approvers are plain strings; `--allow-X` is a privilege
  bit, not object-capability security.
- **No policy language.** A `require`/`window` predicate is a shell exit code, not
  Rego/Cedar/CUE; severity is two levels (block/warn); the calendar lives outside
  the DSL against an injected `OPS_NOW`.

## Implementation

New tier(s); reuses the safety/skip resolver, `@error`, and `--json`. Not in the
OPS-228 slice. `--enforce` and the audit record are the first implementation
slice and a prerequisite for OPS-276/277/278.
