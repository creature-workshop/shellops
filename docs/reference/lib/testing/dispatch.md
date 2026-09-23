# lib/testing/dispatch.sh (module)

Label-driven impacted-test dispatch for Test Impact Analysis (TIA).

Reads area/* labels from a code review, resolves the per-suite test files for
those areas through the resolver, and dispatches each suite to its framework
runner.

Selection is the selectors' (lib/testing/selectors/api.sh): the run is the
union of their answers, and a file no selector claims widens it. What stays
here sits above selection: the widening rules, the net-new rule, and the
plan a run executes. Only the label read touches the network, behind
__testing__dispatch__fetch_labels, so the routing is unit-testable.

Suite -> runner mapping: a resolved test set is suite-keyed ({"<suite>": [files]}).
Each suite in the areas `suites` config carries a "runner" field naming the
runner that executes it (e.g. {"bats": {"runner": "bats", ...}}); the runner
defaults to the suite key when absent. Dispatch looks the runner up per suite and
forwards the suite's files as positional arguments to testing__run, which the
registered <runner>_run_selected consumes.

Every dispatched run leaves a metrics record behind (lib/testing/metrics/api.sh):
the decision it reached, the suites it ran, and how long they took.

Usage:
  import "$SHELLOPS_DIR/lib/testing/dispatch.sh"
  import "$SHELLOPS_DIR/lib/testing/frameworks/bats/bats.runner.op.sh"   # register runners
  import "$SHELLOPS_DIR/lib/testing/frameworks/cargo/cargo.runner.op.sh"

  testing__run_impacted "$area_names"           # resolve + dispatch for explicit areas
  testing__plan "$area_names"                   # resolve only: print the plan, run nothing
  names="$(testing__area_names_from_review)"    # read area/* labels off the review

## Public functions

### `testing__areas_from_labels`

Maps a list of code-review label names to the sorted, unique area names they
encode: keeps only the area/* labels and strips the prefix.

  labels  [<label>, ...]  the review's full label set

Usage: testing__areas_from_labels "$labels"

### `testing__labels_force_full`

Prints the struct boolean for whether a review's label set carries the
testing/full-suite label.

  labels  [<label>, ...]  the review's full label set

Usage: if @is_true "$(testing__labels_force_full "$labels")"; then ... fi

### `testing__config_changed`

True when a set of changed paths includes the active testing-config file -- the
file areas__load_areas_config resolves the areas/suites from (areas__config_path: an
inline manifest, a named testmap, or the sibling testmap.json). The caller then
classifies the edit (testing__config_edit): one that only adds cannot change what
an existing area selects, while any other cannot be trusted to map its own
change and runs the full suite. False when the repo resolves no config path or
the config file is untouched.

  changed_paths  [<file>, ...]

Usage: testing__config_changed "$changed_paths"

### `testing__config_edit`

Classifies the edit a testing config took from one version to another:
additive when it only adds areas, tests on an area, or suites; remapping when
it changes what an existing area or suite selects (a source path, a full_suite
or inert flag, a suite's configuration, or a removal). Prints the kind, the
areas the edit added, and one line per remapping it found.

  testing__config_edit "$base" "$head"
  ->  {"kind": "additive", "added_areas": ["lib.beta"], "remapped": []}

  base  The config before the edit (from areas__load_areas_config or areas__config_at_ref)
  head  The config after it

Usage: testing__config_edit "$base_config" "$head_config"

### `testing__run_impacted`

Resolves the impacted tests for a set of areas and dispatches each suite to its
runner. The overall exit code is non-zero if any suite failed.

With no testing config it runs the full suite (every registered framework): a
repo opts into selection by adding a testing block, never out of it. With one,
the full suite runs when it is forced, when the config was remapped or changed
with no base to compare against, or when no area/* label is present; a config
edit that only adds areas, tests, or suites selects as the labels ask, with
the added areas joined in. A changed file under no area is handled by its git
status: an edit, removal, rename, or copy is mapping drift and runs the full
suite; an added file in a purely net-new review runs only those files' own
derived tests (the full suite when no runner claims them, or when the review
also edits code).

Parameters:
  area_names    [<area>, ...]  bare area names (e.g. from testing__areas_from_labels)
  changed_paths [<file>, ...]  the review's changed files (optional, empty default)
  added_paths   [<file>, ...]  the subset git reports as added (optional, empty)
  options       {force_full, own, base_config}  force_full runs the full
                suite, as if TESTING_FULL_SUITE were set; own runs the named
                areas' own tests and none of their importers', as a site
                running an adaptor's floor asks; base_config is the testing
                config at the review's base, read to classify an edit to it
                (all optional)

Usage: testing__run_impacted "$area_names" ["$changed_paths" ["$added_paths" ["$options"]]]

### `testing__plan`

Resolves the selection and prints the plan; it does not run tests. Same
arguments as testing__run_impacted. Returns 1 without a plan when the suites
config is invalid.

The plan settles what the config allows first -- no config, a forced run, a
remapping edit of the config -- and hands everything else to the selection
stage (__testing__dispatch__plan_selection) with the review's area names, the
areas an additive config edit added joined in. A plan reached through an
additive edit carries config_edit, so its record says the edit was classified
rather than run wide.

Usage: testing__plan "$area_names" ["$changed_paths" ["$added_paths" ["$options"]]]

### `testing__run_full_suites`

Runs every configured suite in full via its runner's run_all role -- the
fail-safe path for area/new. testing__run with no files invokes <runner>_run_all
(bats runs all of test/; cargo runs the whole workspace), so this never depends
on the per-area mapping being complete.

  suites  {"<suite>": {"runner": <id>, ...}, ...}  the areas `suites` config

Every suite is attempted; returns 1 if any runner is unregistered or its run
fails, 0 only when all succeed.

Usage: testing__run_full_suites "$suites"

### `testing__run_suite`

Runs one configured suite through its runner, by the name the testing config
gives it: in full, the way a dedicated full-suite job does, or narrowed to
the given test files, as a traced run does one file at a time. The suite's
runner sees the files it is handed or every test it has, and its report
lands wherever that runner leaves one. Writes no metrics record, since one
suite is not the full run the rollout baseline measures. Fails when the
repo has no testing config, the config does not validate, or no suite has
the name.

Usage: testing__run_suite "<suite>" [file...]

### `testing__run_all_frameworks`

Runs every registered framework's full suite -- the full-suite path for a repo
with no testing config, where there are no configured suites to scope to. Only
the adapters the repo imported are registered, so it runs exactly the repo's
frameworks, never another project's.

Every framework is attempted; returns 1 if any run fails, 0 when all succeed or
none is registered.

Usage: testing__run_all_frameworks

### `testing__dispatch_selected`

Dispatches a suite-keyed selection of test files to the runners that execute them.

  selected  {"<suite>": [<file>, ...], ...}  e.g. from testing__tests_for_areas
  suites    {"<suite>": {"runner": <id>, ...}, ...}  the areas `suites` config

Each suite is routed to its runner (suites.<suite>.runner, defaulting to the
suite key) and run via testing__run with the suite's files as positional
arguments. Every suite is attempted; the function returns 1 if any suite failed
(an unregistered runner counts as a failure) and 0 only when all succeeded.

Usage: testing__dispatch_selected "$selected" "$suites"

### `testing__review_labels`

Reads the current code review's full label set as a struct array.

Reads its forge context from environment variables:
  FORGE_REVIEW_IID       code review identifier (falls back to CI_MERGE_REQUEST_IID)
  FORGE_API_URL          forge REST API base URL (falls back to CI_API_V4_URL)
  FORGE_PROJECT_ID       forge project id (falls back to CI_PROJECT_ID)
  FORGE_TOKEN            read-scoped auth token (falls back to GITLAB_TOKEN,
                         FORGE_PR_TOKEN, CI_JOB_TOKEN)

Outside a code-review pipeline it logs and returns an empty array (so the caller
stays non-blocking); it returns 1 only on a genuine misconfiguration (missing API
URL/project/token) or an API failure. This reads the live label set from the
API, so a label added mid-review counts.

Usage: testing__review_labels

### `testing__area_names_from_review`

Reads the current code review's area/* labels and returns the bare area names.
Thin wrapper over testing__review_labels + testing__areas_from_labels.

Usage: testing__area_names_from_review

## Private functions

- `__testing__dispatch__decide`
- `__testing__dispatch__strip_area_prefix`
- `__testing__dispatch__full_suite_forced`
- `__testing__dispatch__own_asked`
- `__testing__dispatch__any_full_suite`
- `__testing__dispatch__widened_line`
- `__testing__dispatch__widened_area`
- `__testing__dispatch__has_drift`
- `__testing__dispatch__pure_net_new`
- `__testing__dispatch__config_edit_for`
- `__testing__dispatch__remapped_line`
- `__testing__dispatch__additive_line`
- `__testing__dispatch__record_run`
- `__testing__dispatch__decision`
- `__testing__dispatch__status_word`
- `__testing__dispatch__plan_selection`
- `__testing__dispatch__plan_from_selections`
- `__testing__dispatch__attach_reached`
- `__testing__dispatch__plan_claimed`
- `__testing__dispatch__areas_to_attach`
- `__testing__dispatch__plan_net_new`
- `__testing__dispatch__plan_scoped`
- `__testing__dispatch__attach_for_plan`
- `__testing__dispatch__scoped_line`
- `__testing__dispatch__execute`
- `__testing__dispatch__observe_none`
- `__testing__dispatch__absorb_row`
- `__testing__dispatch__invoke_runner`
- `__testing__dispatch__note_row`
- `__testing__dispatch__observe_all_frameworks`
- `__testing__dispatch__observe_full_suites`
- `__testing__dispatch__observe_selected`
- `__testing__dispatch__merge_selected`
- `__testing__dispatch__run_suite_in_full`
- `__testing__dispatch__with_flaky_count`
- `__testing__dispatch__suite_config`
- `__testing__dispatch__run_framework_in_full`
- `__testing__dispatch__run_suite`
- `__testing__dispatch__note_skipped_row`
- `__testing__dispatch__note_joined_row`
- `__testing__dispatch__fetch_labels`

## Constants and variables

### `__testing__dispatch__MERGE_SELECTED` (private constant)

Co-located filter that unions two suite-keyed selection maps, resolved under
$SHELLOPS_DIR.

### `__testing__dispatch__FULL_SUITE_LABEL` (private constant)

The review label that forces a full run, bypassing impacted-test selection.

### `__testing__dispatch__CONFIG_EDIT` (private constant)

Co-located filter that classifies a testing-config edit between a review's
base and head as additive or remapping.

