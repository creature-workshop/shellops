# Step results, failure handling, and the pipeline signature

Design record for how `.ops` captures and inspects the outcome of a step (`@step`),
how an author handles failure (the `catch` guard that complements `try`/`catch`),
how the runtime handles networks, and how a pipeline declares its dependency and
parameter surface. Cross-cutting synthesis; the per-construct specs own the
detail and point here: [error-handling](error-handling.md) (the
`try`/`catch`/`throw` + `@error` foundation), [steps](steps.md),
[control-flow](control-flow.md), [dependency-constructs](dependency-constructs.md),
[type-system](type-system.md), [env-block](env-block.md), [drilling](../drilling.md).

> **Status (2026-06-13).** The **failure-handling model (§2–5) is converged** from
> a design session — it supersedes an earlier `Poll<Result>` / standalone-guard /
> value-vs-reference-kind sketch (see §5, *What this retired*). The **network
> (§6–7) and header-signature (§8) sections remain provisional** — surfaced in
> that session but not re-litigated, and carrying open audit flags. None of this
> is implemented or required by the OPS-228 slice. Sections tag themselves
> **converged**, **provisional**, or **open**.

## 1. Guiding principle

Two ideas run through all of it:

- **Statically enforce good patterns; delete unnecessary footguns.** Where a
  mistake has one obviously-correct prevention, the compiler does it.
- **Correct-by-default, tunable when needed (the "pit of success").** The common
  path falls into good behavior with no ceremony; levers exist for the rare case
  but are never required.

## 2. Capture is a typed binding *(converged)*

Every capture is the language's universal `@<type> NAME = <expr>` binding. The
type says how to read the step's outcome:

- **A value type** (`@semver`, `@string`, `@int`, …) → `$NAME` is the step's
  output, validated as that type:

  ```ops
  @semver VERSION = git.bump()        # $VERSION is a validated semver value
  ```

- **`@step`** → `$NAME` is a value-less **handle**: the step itself, carrying
  metadata (`.ok`, `.error`, with room for `.duration`, `.exit-code`, …). Use it
  to **name** a step (for drilling), to **guard** it, or to **inspect** its
  outcome — when you don't consume its output value:

  ```ops
  @step fetch = git.fetch()           # $fetch.ok / $fetch.error; drillable; no output value
  ```

`@step` is the one type that yields a handle instead of a value, and the only
type that takes no value and no `[list]` modifier. This replaces the earlier
"value kind vs reference kind" split: there are not two kinds — **every type
yields a value except `@step`, which yields a handle.** (`@void` was considered;
`@step` is more honest, since the binding is not nothing — it carries real
metadata.)

**`as` retires into `@step`.** A named step capture (`git.fetch() as fetch`)
becomes `@step fetch = git.fetch()` — one capture spelling, name-first like every
other binding. This is the **addressing backbone of drilling**: per-step drill
files key on the captured name (see [drilling](../drilling.md)), so the unified
capture is one addressing model for the whole language.

## 3. Handling failure *(converged)*

### Propagate by default; trap with a guard

A capture with **no guard propagates** its failure to the enclosing `try`/`catch`
— the terse, common case:

```ops
@semver VERSION = git.bump()          # on failure, propagates; $VERSION is valid if you reach the next line
```

A capture with a **`catch` guard traps** the failure and handles it right there:

```ops
@semver VERSION = git.bump() catch err {
  log.error(err.message)
  throw err
}
```

That is the whole decision: **a guard means "handle it here"; no guard means "let
it propagate."** It is visible at the binding — you never have to know which
capture *kinds* trap, because they all behave the same. It also kills shell's
silent-nonzero footgun *structurally*: a failed step never silently continues —
it either propagates, or hits a guard whose body you had to write. (No `must-use`
check is needed to enforce that; the default is already safe.)

### `catch err { }` is the one failure handler

`catch` appears in exactly two positions with one meaning — *handle the failure
of the thing immediately before this block, binding the `@error` as `err`*:

```ops
try { release() } catch err { … }                # after a try block
@step f = git.fetch() catch err { … }            # as a capture suffix
```

The guard is a **suffix on the binding**, not a floating statement — so there is
no `catch $node`-with-no-`try` to misparse, and the binding keeps its own name
(`$f`, `$VERSION`). `err` is a fresh `@error` ([error-handling](error-handling.md))
— `err.key`, `err.message`, `err.help`, etc. For a `@step`, `$f.error` *also*
persists past the handler for later inspection/drilling — the same value, a longer
lifetime than the handler-scoped `err`.

(`@error err { }` — using the bound type as the handler introducer — was
considered for grammatical uniformity, and rejected: it would put `@error` into
triple duty (type, `throw @error { }` constructor, handler), and `finally`
remains a keyword regardless, so the consistency payoff is partial. `catch` keeps
the handler role lexically distinct.)

### Must-diverge iff the binding has a value

A guard body may end in `return` / `throw` / `continue` / `break`. The rule:

- **Value capture** (`@semver V = …`) — the guard **must diverge**. Otherwise
  control falls through to code using `$V` when no value was produced. Diverging
  makes `$V` provably valid afterward — the Rust `let Ok(x) = … else { }` /
  Swift `guard let` guarantee, earned cheaply at the one site that matters.
- **`@step`** (no value) — the guard **may fall through**. There is nothing to
  protect; you log and `continue`, and `$f.ok` reads `false` downstream —
  meaningful precisely because you trapped and continued.

```ops
@step f = git.fetch() catch err {
  log.warn(err.message)
  continue                            # @step: may continue; $f.ok is false from here
}
```

### Op-failure vs domain-status *(converged)*

A step fails (`catch` fires) on **op-execution failure** — network down, binary
missing, the op threw. A **domain status** — e.g. an HTTP 500 the op returned
after running fine — is *success*; branch on it in normal flow (`$result.status`),
not in `catch`. Collapsing the two yields error handling that can't tell "server
said no" from "DNS is down," so they stay separate.

## 4. Choosing a failure shape *(converged)*

| You want to… | Write | Notes |
| --- | --- | --- |
| Let a failure propagate (the default) | `@type V = step()` | lands in the enclosing `try`/`catch`; `$V` valid below |
| Handle a capture's failure here | `@type V = step() catch err { … }` | must diverge if `V` is a value |
| Name / inspect / guard a step, ignore its output | `@step f = step() [catch err { … }]` | `$f.ok` / `$f.error`; drillable; guard may `continue` |
| Wrap a block | `try { } catch err { } finally { }` | block-level; `finally` always runs |
| Raise a failure | `throw key "msg"` · `throw $err` · `throw @error { … }` | three forms, graded by ceremony |
| Branch on a trapped error | `match err.key { … }` inside a guard | reuse `match`, not a new mechanism |

One handler keyword (`catch`), one raise keyword (`throw`), one error type
(`@error`). Branching on a trapped failure is `match err.key` — not a second tool.

## 5. What this retired *(converged)*

Dropped from the earlier sketch, deliberately, to keep failure handling light —
recorded so the cuts read as decisions, not omissions:

- **`Poll<Result<Out, Error>>` framing and the `Waiting` state** — modeled an
  async state that cannot occur on a synchronous fork+exec target, and fought
  drilling (drilling a `Waiting`/deferred step is incoherent). A captured step is
  `Ok(value)` or `Err(@error)`; there is no third arm.
- **The `lazy` pipeline marker** — async/await is a general-programming need below
  the frequency bar for an ops DSL, and it collides with drilling. The rare
  await-a-producer case falls to capture + guard instead.
- **The value-vs-reference *kind* system** — collapsed (every type yields a value
  except `@step`). No `@step[space]` kind-error to explain.
- **The standalone `catch $node` guard** — now a binding suffix
  (`= step() catch err { }`), removing the parse ambiguity.
- **`needs [...] then { } catch { }`** — declarative `needs`/`wants` (header and
  step-modifier) covers ordering; the inline await-and-recover case it served is
  rare in ops and falls to capture + guard. Cutting it leaves `catch` with one
  consistent meaning (handle the failure of the preceding `try` block or capture).
- **`must-use` as the load-bearing footgun-killer** — unnecessary once trapping is
  opt-in: because propagate is the safe default, no failure is silently swallowed
  by construction. A plain unused-binding lint may still warn, but it is not
  load-bearing.

## 6. Network handling *(provisional — surfaced, not re-litigated)*

For an operations language, network *mechanism* is below the line the author
should reason at — as kernel scheduling is below a Node author.

- **Hide mechanism.** Retry, backoff, jitter, timeout, transient 5xx, 429,
  resets, DNS flaps — runtime-handled by default. This encodes the Fallacies of
  Distributed Computing once, centrally, instead of each author re-confronting
  them (usually wrongly).
- **Surface semantics.** Terminal failures and retry-safety are real
  orchestration concerns and stay visible.
- **Retry-safety is op metadata**, declared in the registry (`--idempotent` /
  `--retry-safe`, mirroring HTTP method semantics). The runtime auto-retries only
  ops marked safe; **unmarked defaults to no-auto-retry** (fail-safe). (Coverage
  caveat: for an unmarked op the runtime does nothing — the benefit tracks
  registry metadata coverage, not all ops.)
- **Below-the-line ≠ invisible.** Auto-handling is **bounded** (max retries, total
  deadline) and **observable** (surfaces attempts / elapsed). Hide correctness
  concerns; never hide cost/latency concerns.

This makes `catch` meaningful: by the time a step resolves to a failure, the
runtime has exhausted its best effort, so the failure is **terminal** — `catch`
never holds a retry loop.

## 7. Cascading network policy *(provisional)*

Policy resolves by specificity: **op-level > scope-level > runtime default**.

- **Op-level — arguments.** `git.fetch(retries: 3, timeout-each: 10s)`. The
  "networkish" capability owns a **reserved set of policy arg-names**; a domain
  arg colliding with one is a **registration-time error**. The timeout type is
  the existing `@duration`.
- **Scope-level.** One knob for every networkish op in a block.
- **Absent → default.** A policy param that resolves to unset null-coalesces to
  the default (forgetting to tune is a *liveness* miss, not a correctness one).
  **Not** the rule for *domain* args, where an unset value should error.

**Open — reconcile the scope construct with `with`.** [with-blocks](with-blocks.md)
already defines `with <op> { }` as RAII: it wraps an op carrying a registered
`--undo`, run on exit. A `with network-policy(…) { }` must either *fit that mold*
(model `network-policy` as a context-manager op that sets policy on enter and
restores it via `--undo`) or use a different construct. The IR already has a
`policy` decorator role and **transitive `safety`**
([dependency-and-safety](../ir/dependency-and-safety.md)), so both a
`policy`-decorator lowering and an *inferred* (transitive, not hand-declared)
"networkish" capability fit the existing model.

## 8. The pipeline header is a signature *(provisional — param axis and `wants` to validate)*

Dependencies and parameters are **declared in the header** and enforced
(used-but-undeclared = error; declared-but-unused = warning), so the head of a
pipeline is its contract — readable without the body. Two axes, each with a
required and an optional keyword, discriminated by sigil:

| Axis | Required | Optional | Referent | Feeds |
| --- | --- | --- | --- | --- |
| Ordering | `needs` | `wants` | `@pipeline` / step | the scheduler |
| Parameters | `requires` | `supports` | `$value` | the CLI / drilling surface |

**Sigil-per-axis is the load-bearing rule:** a `$value` in `needs`/`wants`, or an
`@pipeline` in `requires`/`supports`, is a parse error — the sigil carries the
axis, which is what makes the near-synonyms safe.

**Open flags (from audit):** the parameter axis (`requires`/`supports`) may be
better folded into the `env = { }` block, which is *already* the pipeline's public
contract — a second parameter surface risks redundancy. And soft-ordering `wants`
is the least-exercised of the four and overlaps with `has [@x] then { }`; confirm
it earns a keyword before this hardens.

## Status summary

| Area | State |
| --- | --- |
| Capture as a typed binding; `@step` is the value-less handle type; `as` retires | converged |
| Propagate-by-default / trap-with-`catch`-guard | converged |
| `catch err { }` the one handler (after `try` or as a capture suffix) | converged |
| Must-diverge iff the binding has a value | converged |
| `needs-then-catch`, `Poll`/`lazy`/`Waiting`, kind system, standalone guard, must-use-as-spine | retired |
| Op-failure vs domain-status | converged |
| Network mechanism hidden / semantics surfaced; retry-safety metadata | provisional |
| Cascading policy + scope-construct-vs-`with` | provisional |
| Header signature; sigil-per-axis | provisional |

## Open questions

- Drilling depth: can drilling address a step's *failure* (`@f.error` / `@f.ok`)
  as well as its value, or only the success value?
- Network policy: does the scope construct reuse `with` (as an `--undo`
  context-manager op) or take a new keyword?
- Is "networkish" an inferred/transitive op capability (preferred) vs a declared
  marker?
- Header parameters: fold `requires`/`supports` into `env = { }`, or keep a
  separate header axis? Does `wants` earn a keyword or fold into `has`?

## Implementation

None of this lands in the OPS-228 slice. Each area is its own tier, specced here
first and given `pending/` conformance fixtures
([test/fixtures/engine/conformance](../../../test/fixtures/engine/conformance)) as
its syntax firms up, so the spec drives the build:

| Tier (existing or new) | Brings |
| --- | --- |
| Step modifiers (T3) | `@step` capture, retire `as` |
| Control flow (T9) | the `catch` guard (suffix form) + must-diverge check |
| Dependency constructs (T11) | header signature, sigil rule; retire `needs-then-catch` |
| New: network policy | registry retry-safety, the policy scope, cascade |
