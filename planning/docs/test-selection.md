# Test Selection: Lifecycle, Rollout, and Operations

How the testing module's impact-based selection is rolled out, kept safe,
maintained, and evaluated. The mechanism is what the industry calls test
impact analysis; here it is simply how testing works — the vocabulary
everywhere is `testing`, never an acronym. The architecture lives in code
(`lib/testing/`, `lib/labels/`); this document is the management plan around
it: the front-door CLI, the order things go live, the invariants that must
hold before each step, and the runbooks for the day-to-day.

## Architecture recap

Selection maps changed files to areas, areas to test files, and test files
to a framework runner.

Three layers, only the last of which may know a framework:

| Layer | Home | Role |
| -- | -- | -- |
| Selectors | `lib/testing/selectors/` | A `@selector.<id>` plugin per source of selection, each answering which tests the changed files select and which files it can speak for, with a confidence: the area map (`areas`, a prior), the trace map (`ground_truth`), a judge (`advisory`); dispatch unions them, and a file no selector claims widens the run (ADR 000036) |
| Resolver | `lib/testing/resolver.sh` | Pure file/path/area logic; owns the `sibling`/`filename` strategies |
| Adapter | `lib/testing/adapter.sh` | Framework registry + runner contract (`<id>_run_selected`, `<id>_run_all`, `<id>_suite_schema`, `<id>_suite_defaults`, optional `<id>_strategies`/`<id>_discover`) |
| Frameworks | `lib/testing/frameworks/<id>/<id>.runner.op.sh` | A `@runner.<id>` plugin per framework (bats, cargo), desugared to the flat contract by the interpreter |

**Labels are the contract between stages.** The applier
(`lib/labels/apply.sh`, `cli/apply-labels`, CI job `shellops/labels/apply`)
reconciles `area/*` onto the merge request as a closed namespace owned by the
diff: stale labels are dropped, touched-area labels a human removed are
re-added, and labels outside `area/*` are never touched. Dispatch
(`lib/testing/dispatch.sh`) reads the review's *live* labels through the
forge API — never `CI_*_LABELS`, which snapshot at pipeline start — so a
human can add `area/*` labels mid-review to pull in more tests.

Each repo opts in through the `testing` key in its `manifest.json`. That key is
either the block inline, or a repo-relative path to a sibling testmap file
(`"testing": "testmap.json"`) holding the same block; a bare sibling `testmap.json`
is picked up even with no `testing` key. The block is validated against
`schema/testmap.schema.json` either way (`load_areas_config` resolves the source).
`testing.areas` declares the areas **explicitly**, each with its own `source`
path — there is no filesystem scan.
Areas may nest, and a sub-area inherits its parent's `full_suite` and `coverage`
unless it overrides them; a changed file maps to the area whose `source` is the
deepest matching prefix. `testing.suites` is the per-runner config, and
`testing.dispatch` says label-driven dispatch gates the pipeline (on since the
phase-2 cutover, ADR 000046).
Area labels are `area/<name>`, with nested areas surfaced as a dotted
`area/parent.child`. Consumers vendor shellops at `shell/.ops/`, so every
consumer pins the selection semantics it runs.

## Discovery taxonomy

A suite's `discovery` array names how that suite maps an area's changed source
files to test files. Strategies fall into three tiers:

- **Universal.** `default` is the only strategy every runner has — it expands to
  that runner's own `suite_defaults.discovery`. A bare suite (no `discovery`)
  behaves as `["default"]`.
- **Common pool (opt-in).** `sibling` (tests co-located under the area's own
  paths) and `filename` (tests under a central `root` whose filename stem
  matches a changed source file) are implemented once by the *resolver*, but a
  runner must opt into them by listing them in `<id>_strategies`. bats opts into
  both; cargo opts into neither. `embedded` (an in-source `#[cfg(test)]`-style
  scan) is a reserved common name, not yet implemented — see OPS-270.
- **Runner-specific.** A runner may define a strategy only it understands via
  `<id>_strategies` + an `<id>_discover` callback the resolver dispatches to for
  any strategy it does not own itself. cargo's package-walk `native` is the
  example.

The composer (`lib/testing/suites_schema.jq`) generates each runner's `discovery`
enum as `["default"] + <id>_strategies`, so the manifest schema accepts exactly
the strategies a runner supports and rejects the rest (a cargo suite naming
`sibling` fails validation, and vice versa). The static mirror in
`schema/testmap.schema.json` is kept in step by the drift guard in
`test/testing-suite-schema.bats`.

## The front door: `ops test`

One CLI owns everything a human or pipeline does with tests: `cli/test`,
POSIX sh-clean bash dispatched by the `ops` wrapper (`shell/ops test` in
consumer repos). The dispatch core (`lib/testing/dispatch.sh`) sits behind it;
`cli/test` adds the analysis verbs and the context-aware default.

```
ops test                      Context-aware run. In review CI (review id +
                              testing config): resolve the review's area/*
                              labels and run the impacted tests. Anywhere
                              else, or with no testing block: full suite.
ops test all                  Explicit full suite (every registered
                              framework's _run_all).
ops test area <name>...       Run named areas per the manifest.
ops test files <path>...      Run what would be selected if these files had
                              changed — feeds hand-picked paths through the
                              same resolver chain CI uses.
ops test plan [paths...]      Dry-run: print the selection (areas → suites →
                              files) without running anything.
ops test scorecard [--json|--check|--markdown]
                              The readiness report (see below). --markdown is
                              the short form a comment carries.
ops test suggest              Walk the repo and propose area updates:
                              unmapped directories that look like areas,
                              and (later) blast-radius candidates from
                              dependency scans.
```

The safety invariants below are `cli/test`'s documented default behavior,
not CI-job special cases — `ops test` on a laptop and in a pipeline obey the
same rules.

## The scorecard: readiness as a number, not a vibe

`ops test scorecard` is the instrument the whole rollout reads from — the
*whole* scorecard, one report covering the testing state of the repo:

- **Mapping health** — top-level directories no area covers (unmapped
  paths), area paths that no longer exist on disk, test globs matching zero
  files, and **orphan tests**: test files no area would ever select — tests
  that silently never run under selection.
- **Per-area rows** — for every area: its paths, suites/framework, test
  count, coverage threshold vs actual, coverage mode (branch vs line), and
  flags (`full_suite` tag, inert).
- **Rollout metrics** — the numbers aggregated from the per-run metrics
  records below: how many runs, how narrow the narrowed ones were, the
  wall clock that bought, and the confidence line: the narrowed and inert
  runs in a row without missed failures since the last would-be escape,
  which is the phase-1 gate read straight off the block. An inert run, one
  selection found nothing to run for, is judged like a narrowed one, since
  a full-suite failure on it is a failure selection missed.

Render targets: a human table on the terminal, `--json` for the
machine-readable artifact the promotion gates and CI reference, and a
rendered card (see Coverage below) for public-facing communication. It runs
as a non-blocking MR warning and as a scheduled job that opens an issue
when the mapping drifts. The mapping-health core is pure read-only over the
manifest and tree — no CI behavior change — so it lands *first*, and
immediately sizes the real unmapped gap on shellops; the coverage and
rollout rows fill in as those sources come online.

## Per-run metrics: the evidence selection is judged on

Selection is a bet that running fewer tests keeps finding the same failures,
and a job log settles nothing. So every dispatched run writes one small JSON
record — `schema/testing-metrics.schema.json` — into
`.ops/testing-metrics/` (`TESTING_METRICS_DIR` moves it), named for when the run
started and which run it was:

- **the decision** — `selected`, `full_suite`, or `none`, with the *reason*
  as a distinct value per path (`no_labels`, `mapping_drift`,
  `full_suite_area`, `net_new`, ...), so a run that could have been narrow
  but was not is attributable rather than merely counted;
- **the areas** selection was asked to cover, and the selected-of-total test
  counts per suite and for the run;
- **the durations and outcome**, per suite and for the run;
- **the selected test files**, for a run that narrowed — the field an escape
  check joins a failing test against;
- **whether label-driven dispatch was on**, which is what makes a record
  written before cutover meaningful;
- **the escape check's verdict**, put on the record once the full suite has
  finished: the would-be escapes the check found, or none. A record the
  check never judged carries no verdict, and the rollup counts its run as
  neither clean nor an escape.

Records are written whether or not `testing.dispatch` is enabled, because the
evidence has to exist before the decision to gate on selection rather than
after it: a phase-1 promotion gate reads a history that phase 0 already
accumulated. Writing one can never fail a run — an unwritable directory is a
warning.

The landing run keeps the directory as a job artifact, so a record outlives
the job that wrote it, and the escape check on the trunk keeps the judged
copy as its own. The scorecard's rollout block aggregates whatever records
the directory holds, which is how the same instrument answers both readiness
questions. A fresh checkout holds none, so the scorecard job collects the
records of the reviews merged over the last month from their head pipelines'
archives, the escapes job's where that job ran there, else the impacted
job's (`action testing collect-records`, ADR 000030), before it scores; the
block then spans the phase rather than one run. The directory is
cached per target branch and a held review is not read again, so a pipeline
fetches only the reviews merged since the last one.

## Build order

1. **`ops test scorecard`** — the instrument. No dependency on anything
   else; its first report drives step 2.
2. **Inert areas + blast-radius tags** — map `planning/`, docs, and other
   no-code paths as explicit no-test areas; tag `lib` (and any area the
   scorecard shows with wide fan-in) `full_suite: true`. Driven by scorecard
   findings, not guesses.
3. **Remaining safety invariants** — status-aware `area/new` policy,
   zero-labels guard, testing meta-area, full-suite overrides.
4. **`cli/test` front door + metrics artifact** — the command tree above,
   wrapping the MR !43 dispatch core; every run emits the metrics artifact
   the scorecard aggregates.
5. **Phase 1 → 2 → 3 of the rollout** (below).
6. **Per-area coverage gates** — can trail the cutover; the existing global
   gate keeps running on full-suite pipelines until the per-area gates
   replace it.

## Rollout phases

Each phase has a promotion gate read from the scorecard. No phase starts
until the previous phase's gate is met. shellops dogfoods every phase before
any consumer sees it.

### Phase 0 — labels only (MR !85)

The `testing` block lands in the shellops manifest; `labels/apply` reconciles
`area/*` on every MR. Nothing consumes the labels yet, so risk is near zero.

Watch passively: do the applied labels match what a reviewer would assign by
hand? Does the reconciler flap (add/remove churn across pushes)?

**Gate to phase 1:** 15–20 MRs with accurate, stable labels, and a
scorecard showing every top-level path mapped or explicitly inert with zero
orphan tests.

### Phase 1 — shadow dispatch (MR !43)

The `testing--impacted` job runs the selected tests *alongside* the full
suites. Every pipeline is a free experiment: the run's metrics record says
what selection covered, so a **would-be escape** — a full-suite failure whose
failing test was not in the selected set — is a join away rather than a
guess. A would-be escape is a mapping bug; fix the mapping before counting
restarts.

**Gate to phase 2:** 20 MRs with zero would-be escapes, all safety
invariants implemented, and a meaningful selection ratio.

### Phase 2 — selection gates merge requests

MR pipelines run only impacted tests. The full suite moves to every merge to
main as the **escape detector**: a main failure whose test was not in the
merged MR's selection is an *escape* — a recorded incident. Fix the mapping,
note the cause. Escapes are the only metric that can kill the project, so
they are the promotion currency.

**Gate to phase 3:** several consecutive weeks of zero escapes on shellops.

shellops runs this phase (ADR 000046): `.gitlab-ci/testing/phase.yml` includes the
gating collection, so the full suite and the escape check run on the trunk
and a landing run runs `shellops/testing/impacted` alone. The shadow
collection beside it is phase 1, one include away.

### The trace selector, in shadow

`@selector.trace` selects by the trace map with confidence `ground_truth`.
On shellops it runs in shadow (`"selectors": {"trace": "shadow"}` in the
testmap): its answer goes on every run's record beside the area selector's,
composed into nothing, and the escape check judges it on its own
(`selector_escapes`). It goes active once it has its own caught count
(OPS-902) and a seeded pass (OPS-999).

### Phase 3 — consumer rollout

One repo at a time: bump the `shell/.ops` submodule, add an `testing` block,
pass through a short shadow phase (phase 1 in miniature) before gating.
First pilot should be a small Rust repo (gimme or git-fu) to exercise the
cargo adapter outside the dogfood repo. A consumer reverts by removing its
`testing` block — `ops test` degrades to the full suite.

## Safety invariants

These must hold before phase 2. Today the system fails *closed* on unmapped
paths: files matching no area contribute no labels, and dispatch treats "no
impacted tests" as a clean no-op (exit 0). Once selection gates pipelines,
that combination means an MR touching only unmapped paths runs zero tests,
green. The invariants close that hole and its neighbors.

1. **Status-aware unmapped policy.** A changed file under no area is handled
   by its git diff status:
   - **Added** files map to an `area/new` label whose selection runs only
     those files' own colocated/derived tests. Net-new code has no
     dependents by definition, so it must not pay full-suite cost.
   - **Modified or deleted** files under no area mean mapping drift —
     existing code the testing config has lost track of. Fall back to the
     full suite and flag it on the scorecard.
2. **Zero labels never means zero tests.** If the repo has an testing config
   but the review carries no `area/*` labels (e.g. `labels/apply` failed —
   it is `allow_failure` by design), `ops test` runs the full suite, never
   a no-op.
3. **The testing module never trusts its own selection.** Changes under
   `lib/testing/`, `lib/labels/`, or `.gitlab-ci/` run the full suite (a
   meta-area whose answer is "everything"). An edit to the testing config
   itself is read against the config at the review's base: one that only
   adds areas, tests, or suites cannot change what an existing area selects,
   so it selects as the review's labels ask with the added areas joined in;
   one that remaps anything (a source path, a `full_suite` or inert flag, a
   suite, or a removal) runs the full suite, as does one whose base cannot
   be read.
4. **Overrides and the escape hatch.** `TESTING_FULL_SUITE=1` (equivalently
   `ops test all`) forces the full suite at the environment level; a
   `testing/full-suite` label forces it for one review; humans may add
   extra `area/*` labels to widen selection (already supported by reading
   live labels).
5. **Inert paths are mapped, not unmapped.** `planning/`, top-level docs,
   and similar no-code paths get explicit areas with no tests, so a docs
   change neither triggers the drift fallback nor runs tests.
6. **An untested code area never passes silently.** An impacted area that is
   neither declared inert nor attached to any test widens the run to the
   full suite. Selecting nothing is right only for a no-code area that says
   so; for code with no tests it would prove nothing.

Activation is split so labeling can run without gating: the presence of a
`testing` block opts a repo into labeling; a separate `testing.dispatch` boolean
(default `false`) opts it into label-driven dispatch, letting a consumer sit
in phase 0/1 before phase 2.

## Load-bearing areas

Some areas are depended on by nearly everything (`lib/structs`, `lib/git`,
the root `lib` modules every entrypoint imports). Path-based selection alone
would under-test changes to them, so the resolver follows the import graph:
an area's tests are its own plus every transitive importer's, and a
selection attaches over the impacted areas together with their importers.
A change to `lib/structs` runs the suites of everything that loads it,
which in shellops is most of the tree, without a tag saying so.

The manual blast-radius tag, a per-area `full_suite: true` field in the
manifest `testing` block, is for what the closure cannot reach: the
selection machinery itself (invariant 3), the CI definitions, and code
loaded by a route the import scanner does not read. Touching a tagged area
runs the full suite. In shellops the tag sits on `lib/testing`,
`lib/labels`, `testing-infra` and the `lib` root, whose import plumbing
every suite loads before any selection runs.

The dependency closure is read per ecosystem by an import provider
(`lib/testing/imports`): the shell provider scans `import` and `.` lines,
the cargo provider reads path and workspace dependencies out of each
manifest. An edge a provider cannot resolve statically (a glob import, a
conditional backend) is an edge the closure does not see, which is what the
tag is for.

## The trace: what a test really reads

The scheduled `shellops/testing/trace` job runs every file-keyed suite one
test file at a time under strace (`lib/testing/trace`, `ops test trace`) and
records, per test, the tracked files it read, the paths it probed for, the
programs it started and the addresses it reached for. The result is the
trace map (`schema/testing-trace.schema.json`), keyed by commit, kept as the
job's artifact and in the per-branch cache the review scorecard reads.

The scorecard audits selection against it: a file a test read that a change
to would not select it is a **trace gap**, advisory, named by file and area.
A gap is closed in the mapping, by tagging the area `full_suite` or
attaching the tests, never by an ignore list.

A suite whose tests reach a service, a daemon or a container says so with
`"reach": "out_of_tree"`: the trace selector never claims a file for it,
and the area selector runs it whole on a change under its `depends_on`
areas, or on any change to code when it declares none. The scorecard's
**reach gap** names a suite seen connecting past loopback or starting
`curl`, `docker`, `kubectl`, `podman` or `ssh` while left in tree.

## Coverage: per-area gates

A global coverage gate is meaningless against a partial test run — and once
coverage is gated per area, it is redundant outright. If every area meets
its threshold, the aggregate takes care of itself. The one precondition is
**mapping totality**: code in no area gets no per-area gate, so per-area
gating is only sound when every path is mapped or explicitly inert — which
is exactly the invariant the scorecard enforces. The scorecard's
unmapped-path lint is what makes retiring the global gate safe.

Thresholds are declared in the manifest as a default with per-area overrides:
`testing.coverage` (e.g. `{min: 90, mode: branch}`) is inherited by every area,
and a per-area `coverage` overrides it field-by-field (nested sub-areas inherit
down the tree). Inert areas (`tests: {}`) carry no coverage requirement — which
is why inert is reserved for genuinely no-code paths.

- **Full-suite pipelines** (main post-merge, and any MR that hit a
  full-suite fallback) measure every area and gate every area against its
  threshold. The standalone workspace-wide tarpaulin `--fail-under` gate
  retires.
- **Selective MR pipelines** instrument only the selected run and gate the
  *touched* areas against their thresholds. Untouched areas carry forward
  their last full-suite measurement (stored alongside the metrics artifact)
  for scorecard display — measurements are records, the manifest is the
  gate.

**Public communication is display, not gating.** The README badge keeps its
familiar meaning — the global percentage, computed as the aggregate of
per-area measurements — it just no longer gates anything. The schmancier
sibling is a rendered scorecard card (SVG): per-area threshold vs actual at
a glance, generated from the same `--json` artifact.

Rust goes first: tarpaulin per-package, with area-to-package attribution
through the cargo adapter's existing file-to-package mapping. Bash coverage
(kcov, already named in `testing.md`) joins the same per-area model when a
bash coverage job exists at all.

Dropping workspace-wide tarpaulin from selective MR pipelines is itself a
major performance win: today it re-runs the entire test suite under
instrumentation on every MR.

## Maintenance

- **The scorecard is the drift detector** — MR warning + scheduled
  issue-opener, as above. Mapping problems surface as scorecard findings,
  not as escaped failures.
- **Label universe** — `sync-labels` keeps the forge's `area/*` label set in
  step with the manifest. Renames self-heal: the reconciler owns `area/*` as
  a closed namespace, so the next push drops the old label and applies the
  new one.
- **Contract stability** — the runner contract (`@runner.<id>` with its
  required roles, desugaring to flat `<id>_<role>` functions) is frozen; a new
  framework is a `.op.sh` plugin drop under `lib/testing/frameworks/`, never a
  dispatcher change. Changes to *selection semantics* (resolver matching,
  sibling/filename derivation, fallback behavior) are minor-version-worthy and
  called out in release notes, because consumers inherit them on submodule
  bump.
- **Reporting stays light.** The scorecard is read on demand: `ops test
  scorecard` prints the full report, `--markdown` the short form a comment
  carries, and every merge request already gets the readiness comment.
  There is no dashboard and no scheduled digest. When a promotion decision
  comes up, read the scorecard and the recent escape tickets (OPS-256) —
  that is the whole process.

## Runbooks

**Add an area.** Declare it under `testing.areas` with its own `source` path
(nest it under a parent area to inherit `full_suite`/`coverage`). Run `ops test scorecard` to confirm no
orphan tests or uncovered directories. `sync-labels` creates the forge
label on the next release.

**Rename an area.** Rename the override key. The reconciler drops the old
`area/*` label and applies the new one on each open MR's next push;
`sync-labels` retires the old label from the forge universe.

**Add a framework.** Author a runner plugin at
`lib/testing/frameworks/<id>/<id>.runner.op.sh` as a `@runner.<id>()`
structural contract whose inner `@`-roles are the runner's behavior:
`@run_selected`, `@run_all`, `@suite_schema`, `@suite_defaults` (required),
plus optional `@strategies` (the common discovery strategies it opts into —
`sibling`/`filename` — see [Discovery taxonomy](#discovery-taxonomy)) and
`@discover` (a runner-implemented strategy, like cargo's `native`). Co-locate a
`suite.schema.json` for its config. The plugin's footer self-loads via the
interpreter (`interpreter_load_runner`), which desugars the contract into the
flat `<id>_<role>` functions the resolver and adapter call by name (the engine's
emit path does the same to POSIX sh), then registers the runner. Import the
`.op.sh` from the consumer's entrypoint. No dispatcher changes.

**Debug a wrong selection.** `ops test plan <paths...>` prints the selection
for a hand-picked file set; `ops apply-labels <paths...>` previews the label
plan. Check the manifest `testing` block for the path prefix that should have
matched (longest prefix wins), then the per-suite derivation
(sibling/filename/explicit overrides).

**Pull the escape hatch.** Set `TESTING_FULL_SUITE=1` at the project or
pipeline level (or run `ops test all`). For one review, apply the
`testing/full-suite` label instead.

**Respond to an escape.** Record the failing test and the merged MR whose
selection missed it. Identify the gap (unmapped path, missing blast-radius
tag, stale override, derivation miss). Fix the mapping in the same change
that fixes the breakage when possible. An escape during phase 1/2 resets
the promotion clock.
