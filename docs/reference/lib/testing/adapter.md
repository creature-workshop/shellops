# lib/testing/adapter.sh (module)

Adapter registry and contract -- the only TIA layer allowed to know a framework,
and only behind a tiny contract.

An adapter is a set of namespaced functions that know how to run one test
framework. It is identified by an id (e.g. "bats", "gotest") and must implement
the contract: for id <X>, the functions

  <X>_run_selected <suite_cfg> <file>...   run the named test files
  <X>_run_all      <suite_cfg>             run the whole suite

Both run roles receive the effective suite config (the runner's defaults overlaid
with the manifest's overrides) as their first argument. A runner reads whatever
layout it needs from it (e.g. cargo's workspace manifest path) or ignores it
(bats discovers its own files under $PROJ/test).
  <X>_suite_schema             print this runner's suite-config JSON Schema
                               fragment (pins runner via const, declares its
                               override fields, additionalProperties:false)
  <X>_suite_defaults           print this runner's default suite config (the
                               effective resolver layout: runner/root/glob/
                               discovery or whatever the runner consumes)
  <X>_strategies               (optional) the discovery strategies this runner
                               opts into beyond "default": the common ones it
                               supports (sibling/filename/embedded) and any of
                               its own. The schema composer enumerates these in
                               the runner's `discovery`; absent -> default only
  <X>_discover                 (optional) implement the runner's non-resolver
                               strategies -- any of its own, and any common
                               strategy it implements itself: "embedded", or
                               "native" -- the framework's own definition of
                               its test set, whether by executing a list
                               command (vitest) or by reading the framework's
                               metadata (cargo's package walk), keyed by area
                               via testing__files_by_area. sibling/filename are
                               resolver-owned
  <X>_coverage_summary         (optional) print the suite's last run as the
                               normalized report lib/coverage/api.sh gates on;
                               only instrumenting runners define it
  <X>_escape_key               (optional) <suite_cfg> print how the escape join
                               reads a JUnit classname this suite's run wrote: "file-path",
                               a repo-relative test file matched against the
                               record's selected files (the default when the
                               role is absent), or "package", a cargo package
                               with an optional ::binary suffix, matched against
                               the record's selected packages
  <X>_selected_packages        (optional) <suite_cfg> <file>... print the
                               packages the files narrow a run to, as a struct
                               array; a runner keyed by package defines it so
                               the record carries what the join matches
  <X>_junit_path               (optional) <suite_cfg> print the absolute path
                               of the JUnit report a run of the suite leaves
                               behind, or nothing when that run writes none;
                               the record counts the run's flaky tests from it

A runner is authored as a @runner.<X> structural-contract plugin, in
lib/testing/frameworks/<X>/<X>.runner.op.sh, whose inner roles (@run_selected,
@run_all, @suite_schema, @suite_defaults, @strategies, @discover, @discover_all,
@coverage_summary, @escape_key, @selected_packages, @junit_path) the interpreter desugars into the flat <X>_<role> functions
above. A plugin holds the contract only; frameworks.sh finds and loads it.

The two schema members make every runner a self-describing plugin: it owns its
layout DEFAULTS (suite_defaults), and the manifest-facing OVERRIDE surface plus
its VALIDATION (suite_schema). Runner layout lives entirely in those fragments,
which the effective `suites` schema COMPOSES into a discriminated union keyed on
`runner` (see testing__suites_schema), so adding a framework needs no edit to the
core manifest schema.

Unlike a single-select dispatcher, this is a registry: many adapters register at
once (no global "active backend" env var), they live inside this module, and the
contract is validated at registration time rather than merely documented -- a
misspelt or missing function fails loudly, naming the offenders.

## Public functions

### `testing__register_adapter`

Registers an adapter by id after validating that it satisfies the contract.

Fails loudly (returns 1) when any contract function is missing, naming every
absent function so the gap is obvious at load time.

Usage: testing__register_adapter "<id>"

### `testing__load_runner`

Loads and registers the runner <id>, whose @runner.<id> plugin file has been
imported: the interpreter desugars its inner roles into the flat <id>_<role>
functions, and the contract check registers it. Does nothing when the runner
is already registered, so loading a runner twice is harmless. Fails, saying
what is wrong, when the plugin is missing a required role.

Usage: testing__load_runner <id>

### `testing__adapter_registered`

Prints the struct boolean for whether an adapter is registered under <id>.

Usage: if @is_true "$(testing__adapter_registered "<id>")"; then ... fi

### `testing__adapter_ids`

Returns the registered adapter ids as a sorted struct array ("[]" when none).

Usage: testing__adapter_ids

### `testing__run`

Runs an adapter under the per-process memory cap (lib/process/memory_cap.sh),
forwarding the suite config to its run role. With no files, invokes
<id>_run_all "$suite_cfg"; with files, invokes <id>_run_selected "$suite_cfg"
"$@". Fails (returns 1) when the id is not registered.

Usage:
  testing__run "<id>" "<suite_cfg>"
  testing__run "<id>" "<suite_cfg>" file...

### `testing__coverage_summary`

Prints a runner's coverage report for the suite's last run, normalized to the
shape lib/coverage/api.sh gates on, by invoking its optional coverage_summary
role. Fails (returns 1) when the id is not registered or the runner measures no
coverage.

Usage: testing__coverage_summary "<id>" "<suite_cfg>"

### `testing__suite_defaults`

Prints a runner's default suite config -- the effective resolver layout it runs
with when a manifest sets no overrides. Falls back to "{}" for an unknown runner
(or one that predates the contract), so dispatch can overlay manifest overrides
uniformly and let the later registration check report a genuinely missing runner.

Usage: testing__suite_defaults "<runner>"

### `testing__runner_strategies`

The discovery strategies a runner opts into, beyond the universal "default":
the common strategies it supports ("sibling"/"filename" implemented by the
resolver, "embedded"/"native" implemented by the runner) plus any of its
own. A runner declares them via the optional <id>_strategies
contract function; a runner that defines none yields [].

Usage: testing__runner_strategies "<runner>"

### `testing__runner_escape_key`

How the escape join reads a JUnit classname a suite's run wrote, by its
runner's optional <id>_escape_key role, which reads the suite config for a
runner whose key depends on it: "file-path" when the runner defines none.

Usage: testing__runner_escape_key "<runner>" "<suite_cfg>"

### `testing__runner_selected_packages`

The packages a runner narrows a run to for the given test files, by its
optional <id>_selected_packages role: [] when the runner defines none, since a
runner without the role selects by file and has no packages to record.

Usage: testing__runner_selected_packages "<runner>" "<suite_cfg>" file...

### `testing__runner_junit_path`

The absolute path of the JUnit report a run of the suite leaves behind, by its
runner's optional <id>_junit_path role: nothing when the runner defines none,
or when its role says the suite's run writes no report.

Usage: testing__runner_junit_path "<runner>" "<suite_cfg>"

### `testing__suites_schema`

Composes the registered runners' suite-config fragments into ONE discriminated-
union JSON Schema document for the manifest's `testing.suites` entries.

Each suite value must be an object carrying a `runner` drawn from the registered
runners (a base-layer enum, so an unknown runner yields a clean error) and must
match exactly one runner's fragment. The fragments pin `runner` via const and
set additionalProperties:false, so the const makes the oneOf branches mutually
exclusive and each runner rejects another runner's fields. The fragments are
inlined into the oneOf (not $ref'd out) so the in-repo validator -- which
resolves only same-document refs -- enforces them wherever the block is embedded.

Usage: testing__suites_schema

### `testing__validate_suites`

Validates a manifest `testing.suites` object against the composed schema (the
registered-runner universe is the source of truth). Returns 0 when valid, 1 with
a diagnostic on stderr otherwise.

Usage: testing__validate_suites "$suites"

### `testing__effective_suites`

Expands a manifest `suites` object into effective suite configs: each suite is
its runner's defaults (testing__suite_defaults) overlaid with the manifest's
overrides, the runner defaulting to the suite key.

Both the dispatch path and the scorecard normalize through here so selection
and scoring agree on the effective config (OPS-274 tracks pointing
lib/testing/dispatch.sh and lib/testing/resolver.sh here too).

  suites  {"<suite>": {"runner": <id>, <overrides>}, ...}

Usage: testing__effective_suites "$suites"

### `testing__suite_patterns`

Normalizes a suite-config pattern field (glob/exclude) to a struct array: a
string becomes a single-element array, an array passes through, anything absent
becomes []. Pure jq, so a pattern whose text is itself valid JSON (e.g. "true")
stays a string and is not re-parsed.

args:
  $1  The suite definition
  $2  The field path (e.g. '.glob')

Usage: testing__suite_patterns "$suite_def" '.glob'

| Argument | Meaning |
| --- | --- |
| `$1` | The suite definition |
| `$2` | The field path (e.g. '.glob') |

### `testing__normalize_tests`

Normalizes an area value's tests to a suite-keyed object: a missing or
non-object value (e.g. the legacy "[]") becomes "{}".

args:
  $1  The area value

Usage: testing__normalize_tests "$area_value"

| Argument | Meaning |
| --- | --- |
| `$1` | The area value |

## Private functions

- `__testing__adapter__missing_contract`
- `__testing__adapter__missing_fn`
- `__testing__adapter__id_eq`
- `__testing__adapter__collect_fragment`
- `__testing__adapter__merge_effective`

## Constants and variables

### `__testing__adapter__CONTRACT` (private constant)

The adapter contract: every registered adapter <id> must define a function
named <id>_<suffix> for each suffix in this struct array.

### `__testing__adapter__SUITES_SCHEMA` (private constant)

Co-located caller that folds the per-runner fragments into one discriminated-
union schema document via the jsonschema module's general primitive, resolved
under $SHELLOPS_DIR.

### `__testing__adapter__REGISTRY` (private constant)

Registry of adapter ids as a struct string array.

