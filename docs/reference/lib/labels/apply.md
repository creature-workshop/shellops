# lib/labels/apply.sh (module)

Area-label reconciler -- area/* label management for merge requests.

This module turns an MR's changed files into the set of area/* labels that
belong on the MR, then reconciles those labels onto the merge request through
the GitLab API.

Layering: the path/area logic is pure and framework-agnostic. It reuses the
resolver (testing__areas_for_paths) and the filesystem area model (areas/api.sh
areas__compute_areas), and only the apply step touches the network -- through two seams
(__labels__apply__send_request for the write, __labels__apply__fetch_established_labels
for the read) so the planning logic is unit-testable without a live GitLab.

Reconcile semantics: area/* is treated as a closed namespace owned by the diff.
The plan's "add" set is the labels for the touched areas; the "remove" set is
every other area label in the repo's area universe. Applying both makes the MR's
area/* labels match the current diff -- stale labels from earlier pushes are
dropped and any touched-area label a human removed is re-added. Labels outside
the area/* universe are never touched.

area/new fallback: a computed area label only sticks if the project already
defines it (GitLab silently drops add_labels for an undefined label). A touched
area whose label is not yet established, and an added file under no area, both
fall back to area/new -- the reserved, always-defined fallback label -- rather
than silently selecting nothing. area/new is part of the managed namespace, so a
stale one is reconciled away once it is no longer due.

A changed file under no area is split by git status: only an added file (net-new
code wanting its own area) earns area/new; an edited or removed file earns no
label.

Usage:
  import "$SHELLOPS_DIR/lib/labels/apply.sh"

  plan="$(labels__plan "$changed" "$added" "$established_labels")"  # add/remove lists
  labels__apply "$changed" "$added"                                # reconcile onto the MR

## Public functions

### `labels__for_areas`

Maps a sorted, unique struct array of area names to the matching area/* label
names.

  area_names ["lib", "cli", ...]

Usage: labels__for_areas "$area_names"

### `labels__universe`

The full area/* label universe for an areas object: every defined area mapped to
its label, plus the reserved area/new. This is the set the reconcile is allowed
to remove from, so area/new is dropped when no longer due.

  areas  the manifest `areas` object (area name -> {paths, ...})

Usage: labels__universe "$areas"

### `labels__plan`

The reconcile plan for a review: which area/* labels to add and which to remove
so the MR's labels match the diff.

  changed             [<file>, ...]  the review's changed files, repo-relative
  added               [<file>, ...]  the subset git reports as added
  established_labels  the area/* labels already defined on the project; a
                      computed label outside this set falls back to area/new

Returns the add and remove label lists; both empty when the repo declares no
areas, so applying the plan is a no-op. area/new is due when a touched area's
label is not yet established, or an added file maps to no area; an edited or
removed file under no area earns no label.

Usage: labels__plan "$changed" "$added" "$established_labels"

### `labels__apply`

Reconciles the area/* labels for a review onto the current merge request via the
GitLab API.

  changed  [<file>, ...]  the review's changed files, repo-relative
  added    [<file>, ...]  the subset git reports as added

Reads its GitLab context from the standard CI environment:
  CI_API_V4_URL          GitLab REST v4 base (e.g. https://host/api/v4)
  CI_PROJECT_ID          numeric project id
  CI_MERGE_REQUEST_IID   MR iid (absent off MR pipelines -> graceful skip)
  GITLAB_TOKEN           write-scoped token; falls back to FORGE_PR_TOKEN,
                         then CI_JOB_TOKEN. A CI_JOB_TOKEN usually lacks the
                         scope to edit labels, so a real PAT/project token is
                         preferred.

Returns 0 (and logs) when there is nothing to do or no MR in context, so the
caller can stay non-blocking. Returns 1 only on a genuine misconfiguration
(missing API base/project/token while there are labels to apply) or an API
failure.

Usage: labels__apply "$changed" "$added"

## Private functions

- `__labels__apply__to_label`
- `__labels__apply__send_request`
- `__labels__apply__fetch_established_labels`

## Constants and variables

### `__labels__apply__NEW_LABEL` (private constant)

The reserved, always-defined fall-back label, so an undefined precise label
never silently drops a touched area from the selection.

### `__labels__apply__AREA_LABELS` (private constant)

The jq program that reads the established area/* labels off a labels-list response.

