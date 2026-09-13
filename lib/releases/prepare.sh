#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/cargo/api.sh" \
  "$SHELLOPS_DIR/lib/forge/api.sh" \
  "$SHELLOPS_DIR/lib/manifest/api.sh" \
  "$SHELLOPS_DIR/lib/rust/api.sh" \
  "$SHELLOPS_DIR/lib/versions/api.sh"

: <<'DOC'
Preparing a release on the default branch, and publishing it: the version
planned from the labels of the reviews merged since the last tag, the
manifest and the crate synced, one commit naming those reviews, the tag on
that commit, both pushed atomically, and then the forge release for the tag.

What a release writes is the repository's own declaration: manifest.json
always, and the crate named under manifest.json's ecosystems.cargo block
(path, default Cargo.toml; workspace, default true) when there is one. A
repository declaring no cargo ecosystem releases manifest.json alone.

release_prepare is the one place a version is recorded: the release commit on
the default branch carries manifest.json and the synced crate, names the merge
requests the release covers, and is the commit the tag lands on. The commit
and its tag push atomically, so a rejected push never leaves an orphan tag
behind; on rejection it re-plans against the moved tip and pushes again,
bounded by RELEASE_PUSH_ATTEMPTS.
DOC

RELEASE_PUSH_ATTEMPTS="${RELEASE_PUSH_ATTEMPTS:-5}"

# What the default branch's tip can already hold for a version; tip_state
# prints one of these and cut_release dispatches on it.
__release__TIP_TAGGED="tagged"
__release__TIP_RECORDED="recorded"
__release__TIP_UNRELEASED="unreleased"

# True once release_prepare has pushed a release, so a caller running both
# phases knows whether there is anything to publish.
__release__PREPARED="$(@false)"

: <<'DOC'
Prepares the release on the default branch: syncs the forge labels, plans the
version, and cuts the release for it. Outcomes, and what brings each about:

  nothing to plan     no merge request landed since the last tag: a re-run,
                      or a push with no reviews behind it. Returns 0.
  already tagged      the planned version has a tag, either form: the
                      pipeline re-ran on a tip that already released. Returns 0.
  already recorded    the tip's manifest.json already holds the version: a
                      branch that carried its own plan commit, or a hand
                      edit. No commit; the tip is tagged and the tag pushed.
  release             merge requests landed since the last tag: manifest and
                      crate synced, one commit naming them, tag, both pushed
                      atomically.
  branch moved        another merge landed while this ran, so the push was
                      rejected: local tag dropped, reset onto the new tip,
                      re-planned fresh. Nothing left to cut ends clean; else
                      retried up to RELEASE_PUSH_ATTEMPTS, then failed.
  planning failed     the merged reviews' labels contradict each other
                      (two meta/ channels), or the version is not semver. Exits 1.
  off the branch      a web, api or trigger pipeline on any other ref, in CI:
                      refused before anything is touched. Exits 1.
DOC
release_prepare() {
  assert_default_branch_ci

  sync_forge_labels

  if ! __release_prepare__version="$(plan_version)"; then
    error "Version planning failed (see log above)."
    exit 1
  fi
  if ! @defined "$__release_prepare__version"; then
    log "No bump needed; skipping release."
    return 0
  fi
  log "Planned version: $__release_prepare__version"

  cut_release "$__release_prepare__version"
}

: <<'DOC'
Creates the forge release for the tag recorded in the manifest.
DOC
release_publish() {
  "$SHELLOPS_DIR/cli/publish-release"
}

: <<'DOC'
Prints true once release_prepare has pushed a release in this process, false
until then.
DOC
release_prepared() {
  printf '%s\n' "$__release__PREPARED"
}

: <<'DOC'
CI containment: release_prepare pushes to the default branch, so in CI it may
only run from a pipeline on that branch. Any other ref reaching here is a
misrouted pipeline (an api/web-source trigger on a feature branch, or a
rules regression) and the only safe response is a hard refusal. Outside CI
(no CI variable), local/manual use is untouched.
DOC
assert_default_branch_ci() {
  if ! @defined "${CI:-}"; then
    return 0
  fi
  if @defined "${CI_COMMIT_BRANCH:-}" && [ "$CI_COMMIT_BRANCH" = "${CI_DEFAULT_BRANCH:-}" ]; then
    return 0
  fi
  fatal "release prepare: refusing to run off the default branch (CI_COMMIT_BRANCH='${CI_COMMIT_BRANCH:-}', CI_DEFAULT_BRANCH='${CI_DEFAULT_BRANCH:-}')."
  exit 1
}

: <<'DOC'
Lands the release for version $1 on the default branch, re-resolving and
retrying up to RELEASE_PUSH_ATTEMPTS times when concurrent merges move the
branch under the push. Records that a release was pushed for
release_prepared.

Each attempt reads what the tip already holds (tip_state) and does the rest:
nothing for a tagged version, the tag alone for a recorded one, the whole
release otherwise.

Returns 0 on a push or a clean no-op (the version is already tagged, or a
concurrent run already cut it); exits non-zero once the attempts are exhausted
or re-planning fails.
DOC
cut_release() {
  __cut_release__version="$1"
  __cut_release__attempt=1

  while : ; do
    case "$(tip_state "$__cut_release__version")" in
      "$__release__TIP_TAGGED")
        skip_tagged "$__cut_release__version"
        return 0
        ;;
      "$__release__TIP_RECORDED") tag_recorded_tip "$__cut_release__version" ;;
      "$__release__TIP_UNRELEASED") cut_fresh_release "$__cut_release__version" ;;
    esac

    if push_release "$__cut_release__version"; then
      __release__PREPARED="$(@true)"
      return 0
    fi

    if [ "$__cut_release__attempt" -ge "$RELEASE_PUSH_ATTEMPTS" ]; then
      fatal "release prepare: push rejected after ${RELEASE_PUSH_ATTEMPTS} attempts; the default branch kept moving."
      exit 1
    fi

    __cut_release__attempt=$((__cut_release__attempt + 1))
    log "Push rejected; the default branch moved. Re-planning onto its new tip (attempt ${__cut_release__attempt}/${RELEASE_PUSH_ATTEMPTS})."

    if ! __cut_release__version="$(resync_onto_default_branch "$__cut_release__version")"; then
      error "Re-planning failed during push retry (see log above)."
      exit 1
    fi

    if ! @defined "$__cut_release__version"; then
      log "A concurrent release already cut the pending version; nothing to push."
      return 0
    fi
  done
}

: <<'DOC'
The tagged arm: version $1 is already released, so there is nothing to do but
say so.
DOC
skip_tagged() {
  log "Tag already exists for ${1}; skipping release."
}

: <<'DOC'
The recorded arm: the tip's manifest already holds version $1, so only the
crate (if it lags) and the tag are missing. The tip is committed only when
the crate sync changed it.
DOC
tag_recorded_tip() {
  log "The tip already records ${1}; tagging it."
  sync_crate_if_any "$1"
  commit_if_changed "$1"
  tag_tip "$1"
}

: <<'DOC'
The unreleased arm: the usual release. Manifest and crate synced, one commit
naming the merge requests, and the tag on it.
DOC
cut_fresh_release() {
  log "Releasing ${1}."
  sync_manifest "$1"
  sync_crate_if_any "$1"
  commit_release "$1"
  tag_tip "$1"
}

: <<'DOC'
Prints what the default branch's tip already holds for version $1:

  tagged      a tag records it, in either form; the release is done
  recorded    manifest.json holds it but no tag does
  unreleased  neither, which is the usual case after a merge

  tip_state 1.2.3  ->  unreleased

Usage: tip_state <version>
DOC
tip_state() {
  __tip_state__tag="$(tag_for_version "$1")"
  if @defined "$__tip_state__tag"; then
    printf '%s\n' "$__release__TIP_TAGGED"
    return 0
  fi
  if [ "$(manifest_get latest)" = "$1" ]; then
    printf '%s\n' "$__release__TIP_RECORDED"
    return 0
  fi

  printf '%s\n' "$__release__TIP_UNRELEASED"
}

# Map RELEASE_BUMP onto a cli/git-bump flag; "auto"/empty stays label-driven.
bump_flag() {
  case "${RELEASE_BUMP:-auto}" in
    ""|auto) ;;
    *) printf -- '--%s' "$RELEASE_BUMP" ;;
  esac
}

: <<'DOC'
Echoes the version to release on stdout, or nothing when no bump is due.

  plan_version [fresh]

A forced RELEASE_BUMP (major/minor/...) drives cli/git-bump directly with that
bump type. Otherwise the version is planned from the labels of the code reviews
merged since the last tag: in CI the first pass trusts the PLANNED_VERSION an
earlier job computed when one is set, while "fresh" -- used on a push retry,
after the branch moved -- always re-plans inline via cli/plan-version, so a
concurrent release that already consumed those labels collapses to an empty
result rather than cutting a duplicate. The picked version is validated
against existing tags via cli/git-bump --from-plan.

Returns non-zero only on a hard planning failure (a contradictory-labels exit or
an invalid picked version), which release_prepare surfaces as a red pipeline.
DOC
plan_version() {
  __plan_version__mode="${1:-}"
  __plan_version__flag="$(bump_flag)"

  if @defined "$__plan_version__flag"; then
    # Intentional word-split: a single --<bump> flag.
    # shellcheck disable=SC2086
    "$SHELLOPS_DIR/cli/git-bump" --dry-run $__plan_version__flag
    return
  fi

  if @defined "${CI:-}" && [ "$__plan_version__mode" != fresh ] && @defined "${PLANNED_VERSION:-}"; then
    __plan_version__picked="$PLANNED_VERSION"
  else
    __plan_version__picked="$("$SHELLOPS_DIR/cli/plan-version")" || return 1
  fi

  if ! @defined "$__plan_version__picked"; then
    return 0
  fi

  "$SHELLOPS_DIR/cli/git-bump" --dry-run --from-plan "$__plan_version__picked"
}

: <<'DOC'
Re-resolves the version to release against the current tip of the default
branch, for use after a rejected push. Echoes that version, or nothing when a
concurrent release has already cut it. Non-zero on a fetch/reset or planning
failure.
DOC
resync_onto_default_branch() {
  git tag -d "$1" >/dev/null 2>&1 || true
  git fetch --quiet --tags origin "$CI_DEFAULT_BRANCH" || return 1
  git reset --hard --quiet FETCH_HEAD || return 1
  plan_version fresh
}

sync_forge_labels() {
  "$SHELLOPS_DIR/action" forge sync-labels
}

sync_manifest() {
  "$SHELLOPS_DIR/cli/sync-manifest" "$1"
}

: <<'DOC'
Prints true when the repository declares a crate to sync, under
manifest.json's ecosystems.cargo.
DOC
has_crate() {
  manifest_get cargo_declared
}

: <<'DOC'
Writes version $1 into the crate when the repository has one; nothing to do
otherwise.
DOC
sync_crate_if_any() {
  if @is_true "$(has_crate)"; then
    sync_crate "$1"
  fi
}

: <<'DOC'
Writes version $1 into the declared crate and refreshes its lockfile,
provisioning the toolchain first.
DOC
sync_crate() {
  __sync_crate__path="$(manifest_get cargo_path)"
  __sync_crate__workspace="$(manifest_get cargo_workspace)"

  "$SHELLOPS_DIR/cli/install" rustup
  "$SHELLOPS_DIR/action" cargo sync-version \
    --workspace "$__sync_crate__workspace" \
    --cargo-path "$__sync_crate__path" \
    "$1"
}

: <<'DOC'
Returns the files a release writes, as an array of paths: the project
manifest and, for a repository with a crate, the lockfile beside its Cargo.toml
and every manifest the version sync writes.

  release_files  ->  ["manifest.json"]                       no cargo declared
  release_files  ->  ["manifest.json", "engine/Cargo.lock", "/p/engine/Cargo.toml"]

The release commit names exactly this set. Committing --all would run git add -A
and sweep whatever the job left untracked in the tree, such as the toolchain
it provisioned to run the sync, into the release.
DOC
release_files() {
  __release_files__own="$(@arr manifest.json)"
  if ! @is_true "$(has_crate)"; then
    printf '%s\n' "$__release_files__own"
    return 0
  fi

  __release_files__crate="$(manifest_get cargo_path)"
  __release_files__lockfile="$(dirname "$__release_files__crate")/Cargo.lock"
  __release_files__manifests="$(crate_manifests)" || return 1
  __release_files__with_lock="$(@push "$__release_files__own" "$__release_files__lockfile")"

  @concat "$__release_files__with_lock" "$__release_files__manifests"
}

: <<'DOC'
The Cargo manifests the version sync writes: the workspace manifest plus every
member that pins an internal dep in workspace mode, the one Cargo.toml
otherwise.
DOC
crate_manifests() {
  __crate_manifests__path="$(manifest_get cargo_path)"
  if @is_true "$(manifest_get cargo_workspace)"; then
    rust_prepare_cargo
    cargo_workspace_sync_manifests "$__crate_manifests__path"
    return
  fi

  @arr "$__crate_manifests__path"
}

: <<'DOC'
Prints the references of the merge requests this release covers, in the
forge's own spelling, comma-separated: every code review merged into the
default branch since the last tag.

  release_refs  ->  !12, !15

Usage: release_refs
DOC
release_refs() {
  __release_refs__since="$(latest_tag_date)"
  __release_refs__branch="$(forge_default_branch)"
  __release_refs__reviews="$(forge_merged_reviews_since "$__release_refs__since" "$__release_refs__branch")"
  __release_refs__numbers="$(@pluck "$__release_refs__reviews" '.iid')"
  __release_refs__refs="$(@map __release__review_ref "$__release_refs__numbers")"

  @join "$__release_refs__refs" ", "
}

__release__review_ref() {
  forge_review_ref "$(@unwrap "$1")"
}

: <<'DOC'
Prints the release commit's message: the version, the merge requests it
covers when there are any, and [skip ci], since nothing gates on a pipeline
for the record itself.

  release_commit_message 1.2.3  ->  chore: release 1.2.3 (!12, !15) [skip ci]

Usage: release_commit_message <version>
DOC
release_commit_message() {
  __release_commit_message__refs="$(release_refs)"
  if ! @defined "$__release_commit_message__refs"; then
    printf 'chore: release %s [skip ci]\n' "$1"
    return 0
  fi

  printf 'chore: release %s (%s) [skip ci]\n' "$1" "$__release_commit_message__refs"
}

: <<'DOC'
Prints true when the release files differ from the tip, which is to say the
sync wrote something the tip does not already record.
DOC
release_files_changed() {
  __release_files_changed__files="$(release_files)"

  @fails @apply git diff --quiet HEAD -- "$__release_files_changed__files"
}

: <<'DOC'
Commits the synced files as the release of version $1: exactly the release
files, so whatever the job left untracked in the tree stays out.
DOC
commit_release() {
  __commit_release__files="$(release_files)"
  __commit_release__message="$(release_commit_message "$1")"

  @apply \
    "$SHELLOPS_DIR/cli/git-commit" \
    -m "$__commit_release__message" \
    -- \
    "$__commit_release__files"
}

: <<'DOC'
Commits the release files for version $1 when the tip does not already record
them; a tip that does is left as it is.
DOC
commit_if_changed() {
  if @is_true "$(release_files_changed)"; then
    commit_release "$1"
  fi
}

: <<'DOC'
Tags the tip with version $1 itself: bare, the same string manifest.json
holds. Readers accept either form (tag_for_version), so a repository with
v-prefixed history keeps resolving.
DOC
tag_tip() {
  git tag -a "$1" -m "$1"
}

: <<'DOC'
Pushes the release commit and its tag to the default branch atomically. Non-zero
when the push is rejected.
DOC
push_release() {
  git push --atomic origin "HEAD:${CI_DEFAULT_BRANCH}" "$1"
}
