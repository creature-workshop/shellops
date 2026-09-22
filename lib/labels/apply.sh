#!/bin/sh

:<<'MODULE'
Area-label reconciler -- area/* label management for merge requests.

This module turns an MR's changed files into the set of area/* labels that
belong on the MR, then reconciles those labels onto the merge request through
the GitLab API.

Layering: the path/area logic is pure and framework-agnostic. It reuses the
resolver (testing_areas_for_paths) and the filesystem area model (areas/api.sh
compute_areas), and only the apply step touches the network -- through two seams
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

  plan="$(labels_plan "$changed" "$added" "$established_labels")"  # add/remove lists
  labels_apply "$changed" "$added"                                # reconcile onto the MR
MODULE

import \
  "$SHELLOPS_DIR/lib/testing/resolver.sh" \
  "$SHELLOPS_DIR/lib/areas/api.sh" \
  "$SHELLOPS_DIR/lib/fingerprint/api.sh" \
  "$SHELLOPS_DIR/lib/http/api.sh"

# The write token, as the chain labels_apply falls back through. A CI_JOB_TOKEN
# usually lacks the scope to edit labels, so which name the value came from is
# the difference between a misconfigured job and a rejected one.
fingerprint_secret GITLAB_TOKEN FORGE_PR_TOKEN CI_JOB_TOKEN

: <<'CONST'
The reserved, always-defined fall-back label, so an undefined precise label
never silently drops a touched area from the selection.
CONST
__labels__apply__NEW_LABEL="area/new"

# CONST: The jq program that reads the established area/* labels off a labels-list response.
__labels__apply__AREA_LABELS="$SHELLOPS_DIR/lib/labels/area_labels.jq"

:<<'PUB_FUN'
Maps a sorted, unique struct array of area names to the matching area/* label
names.

  area_names ["lib", "cli", ...]

Usage: labels_for_areas "$area_names"
PUB_FUN
labels_for_areas() {
  @unique "$(@map __labels__apply__to_label "$1")"
}

:<<'FUN'
@map callback: one area name (wrapped) to its "area/<name>" label.

  $1 area name (wrapped)
FUN
__labels__apply__to_label() {
  printf 'area/%s' "$(@unwrap "$1")"
}

:<<'PUB_FUN'
The full area/* label universe for an areas object: every defined area mapped to
its label, plus the reserved area/new. This is the set the reconcile is allowed
to remove from, so area/new is dropped when no longer due.

  areas  the manifest `areas` object (area name -> {paths, ...})

Usage: labels_universe "$areas"
PUB_FUN
labels_universe() {
  @unique "$(@push "$(labels_for_areas "$(@keys "$1")")" "$__labels__apply__NEW_LABEL")"
}

:<<'PUB_FUN'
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

Usage: labels_plan "$changed" "$added" "$established_labels"
PUB_FUN
labels_plan() {
  __labels__plan__labels_apply__plan__config="$(load_areas_config)"
  if ! @defined "$__labels__plan__labels_apply__plan__config"; then
    @obj '.add' "$(@arr)" '.remove' "$(@arr)"
    return 0
  fi

  __labels__plan__labels_apply__plan__areas="$(compute_areas "$__labels__plan__labels_apply__plan__config")" || return 1
  __labels__plan__labels_apply__plan__names="$(testing_areas_for_paths "$__labels__plan__labels_apply__plan__areas" "$1")"
  __labels__plan__labels_apply__plan__precise="$(labels_for_areas "$__labels__plan__labels_apply__plan__names")"

  # Only labels the project already defines can be applied; the rest fall back to
  # area/new (GitLab drops add_labels for undefined labels).
  __labels__plan__labels_apply__plan__established="$(@intersect "$__labels__plan__labels_apply__plan__precise" "$3")"
  __labels__plan__labels_apply__plan__unestablished="$(@difference "$__labels__plan__labels_apply__plan__precise" "$3")"

  # Only an added unmapped file earns area/new; an edited or removed one is drift
  # and earns no label.
  __labels__plan__labels_apply__plan__unmapped="$(testing_unmapped_for_paths "$__labels__plan__labels_apply__plan__areas" "$1")"
  __labels__plan__labels_apply__plan__unmapped_added="$(@intersect "$__labels__plan__labels_apply__plan__unmapped" "$2")"

  __labels__plan__labels_apply__plan__add="$__labels__plan__labels_apply__plan__established"
  if [ "$(@len "$__labels__plan__labels_apply__plan__unestablished")" -gt 0 ] || [ "$(@len "$__labels__plan__labels_apply__plan__unmapped_added")" -gt 0 ]; then
    __labels__plan__labels_apply__plan__add="$(@unique "$(@push "$__labels__plan__labels_apply__plan__established" "$__labels__apply__NEW_LABEL")")"
  fi

  __labels__plan__labels_apply__plan__universe="$(labels_universe "$__labels__plan__labels_apply__plan__areas")"
  __labels__plan__labels_apply__plan__remove="$(@difference "$__labels__plan__labels_apply__plan__universe" "$__labels__plan__labels_apply__plan__add")"

  @obj \
    '.add' "$__labels__plan__labels_apply__plan__add" \
    '.remove' "$__labels__plan__labels_apply__plan__remove"
}

:<<'PUB_FUN'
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

Usage: labels_apply "$changed" "$added"
PUB_FUN
labels_apply() {
  __labels__apply__iid="${CI_MERGE_REQUEST_IID:-}"
  if [ -z "$__labels__apply__iid" ]; then
    log "labels/apply: no merge request in context (CI_MERGE_REQUEST_IID unset); skipping."
    return 0
  fi

  # Cheap manifest check before any network read: a repo with no testing config
  # has nothing to reconcile.
  if @is_false "$(has_areas_config)"; then
    log "labels/apply: no areas config; nothing to reconcile."
    return 0
  fi

  __labels__apply__base="${CI_API_V4_URL:-}"
  __labels__apply__project="${CI_PROJECT_ID:-}"
  __labels__apply__token="${GITLAB_TOKEN:-${FORGE_PR_TOKEN:-${CI_JOB_TOKEN:-}}}"

  # The established area/* labels gate the area/new fallback. Read them when we
  # have creds; without creds treat none as established, so the plan still
  # surfaces whether anything is due (and we error below only if it is).
  if [ -n "$__labels__apply__base" ] && [ -n "$__labels__apply__project" ] && [ -n "$__labels__apply__token" ]; then
    __labels__apply__established="$(__labels__apply__fetch_established_labels \
      "$__labels__apply__base" "$__labels__apply__project" "$__labels__apply__token")"
  else
    __labels__apply__established="$(@arr)"
  fi

  __labels__apply__plan="$(labels_plan "$1" "$2" "$__labels__apply__established")" || return 1
  @let "$__labels__apply__plan" __labels_apply__ add remove
  @defined "$__labels_apply__add" || __labels_apply__add="$(@arr)"
  @defined "$__labels_apply__remove" || __labels_apply__remove="$(@arr)"

  __labels__apply__add_csv="$(@join "$__labels_apply__add" ",")"
  __labels__apply__remove_csv="$(@join "$__labels_apply__remove" ",")"

  if ! @defined "$__labels__apply__add_csv" \
    && ! @defined "$__labels__apply__remove_csv"; then
    log "labels/apply: no area labels touched by this diff; nothing to reconcile."
    return 0
  fi

  if [ -z "$__labels__apply__base" ] || [ -z "$__labels__apply__project" ] || [ -z "$__labels__apply__token" ]; then
    error "labels/apply: cannot apply labels -- need CI_API_V4_URL, CI_PROJECT_ID, and a token (GITLAB_TOKEN/FORGE_PR_TOKEN/CI_JOB_TOKEN)."
    return 1
  fi

  log "labels/apply: reconciling MR !${__labels__apply__iid} (add: [${__labels__apply__add_csv}], remove: [${__labels__apply__remove_csv}])"

  __labels__apply__send_request \
    "$__labels__apply__base" \
    "$__labels__apply__project" \
    "$__labels__apply__iid" \
    "$__labels__apply__token" \
    "$__labels__apply__add_csv" \
    "$__labels__apply__remove_csv" >/dev/null
  __labels__apply__status=$?
  @unlet __labels_apply__ add remove
  return "$__labels__apply__status"
}

:<<'FUN'
Network seam: issues the GitLab "update merge request" REST call that applies
the add/remove label sets. Isolated as its own function so tests can stub it
without a live API.

GitLab's MR update endpoint takes add_labels/remove_labels as comma-separated
name lists and treats them as a set operation against the MR's existing labels,
leaving every other label intact -- exactly the reconcile we want. Empty sets
are omitted from the body so an empty add never reads as "clear all labels".

  $1 api_base   $2 project_id   $3 iid   $4 token   $5 add_csv   $6 remove_csv
FUN
__labels__apply__send_request() {
  __labels__apply__send_request__url="${1}/projects/${2}/merge_requests/${3}"

  __labels__apply__send_request__body="$(@obj)"
  if [ -n "$5" ]; then
    __labels__apply__send_request__body="$(@set "$__labels__apply__send_request__body" '.add_labels' "$5")"
  fi
  if [ -n "$6" ]; then
    __labels__apply__send_request__body="$(@set "$__labels__apply__send_request__body" '.remove_labels' "$6")"
  fi

  __labels__apply__send_request__opts="$(@obj \
    '.auth' "Bearer $4" \
    '.content_type' 'application/json')"

  http_request "PUT" \
    "$__labels__apply__send_request__url" \
    "$__labels__apply__send_request__body" \
    "$__labels__apply__send_request__opts"
}

:<<'FUN'
Network seam: reads the project's defined area/* labels (the "established" set
the plan gates the area/new fallback on). Isolated so the planner stays
unit-testable without a live API.

A failed or forbidden read returns an empty array rather than erroring, so a
transient label read never blocks the reconcile: worst case every computed label
reads as unestablished and the diff falls back to area/new (the safe direction).
Reads the first page (per_page=100); a project with more than 100 labels would
under-report, again only ever erring toward area/new.

  $1 api_base   $2 project_id   $3 token
FUN
__labels__apply__fetch_established_labels() {
  __labels__apply__fetch_established_labels__labels_apply__fetch__url="${1}/projects/${2}/labels?per_page=100"
  __labels__apply__fetch_established_labels__labels_apply__fetch__opts="$(@obj '.auth' "Bearer $3")"

  if ! __labels__apply__fetch_established_labels__labels_apply__fetch__resp="$(http_request "GET" "$__labels__apply__fetch_established_labels__labels_apply__fetch__url" "" "$__labels__apply__fetch_established_labels__labels_apply__fetch__opts")"; then
    @arr
    return 0
  fi

  @jq "$__labels__apply__AREA_LABELS" "$__labels__apply__fetch_established_labels__labels_apply__fetch__resp"
}
