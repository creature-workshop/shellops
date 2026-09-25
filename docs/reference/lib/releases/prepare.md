# lib/releases/prepare.sh (module)

Preparing a release on the default branch, and publishing it: the version
planned from the labels of the reviews merged since the last tag, the
manifest and every ecosystem's version files synced, one commit naming those
reviews, the tag on that commit, the commit pushed with the forge asked to
run nothing for it and the tag pushed on its own so its run happens, and
then the forge release for the tag.

What a release writes is the repository's own declaration: manifest.json
always, and every version file the ecosystems the manifest declares name
(lib/ecosystems/api.sh). A repository declaring no ecosystem releases
manifest.json alone.

releases__release_prepare is the one place a version is recorded: the release commit on
the default branch carries manifest.json and the synced version files, names
the merge requests the release covers, and is the commit the tag lands on. The
commit pushes first and the tag only once the commit has landed, so a rejected
push never leaves an orphan tag behind; on rejection it re-plans against the
moved tip and pushes again, bounded by RELEASE_PUSH_ATTEMPTS.

## Public functions

### `releases__release_prepare`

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
                      the ecosystems' files synced, one commit naming them,
                      tag, the commit pushed and then the tag.
  branch moved        another merge landed while this ran, so the push was
                      rejected: local tag dropped, reset onto the new tip,
                      re-planned fresh. Nothing left to cut ends clean; else
                      retried up to RELEASE_PUSH_ATTEMPTS, then failed.
  planning failed     the merged reviews' labels contradict each other
                      (two meta/ channels), or the version is not semver. Exits 1.
  off the branch      a web, api or trigger pipeline on any other ref, in CI:
                      refused before anything is touched. Exits 1.
  off the rc          the plan is a stable a promotion earned and the tip
                      holds something other than the rc's tag. Exits 1.

### `releases__check_stable_earned_from_rc`

Refuses the cut when version $1 is a stable a promotion earned and the tip
does not hold what the rc's tag holds. A stable is earned from the rc it was
proven as (ADR 000025), and ops promote checks the same before it opens the
merge request; this is the check the tag itself is priced at, so nothing
landed between the two mints a stable no forge ran.

A clean version on a repository releasing per merge is nobody's promotion
(ADR 000029) and is not gated, and neither is a prerelease.

  <default-channel: dev>  releases__check_stable_earned_from_rc 0.66.0-dev.4  ->  passes, ungated
  <default-channel: dev>  releases__check_stable_earned_from_rc 0.66.0        ->  exits 1 off the rc tag

### `releases__stable_is_promoted`

Prints true when version $1 is one a promotion earned: a clean version on a
repository whose ordinary merge plans a dev prerelease instead (ADR 000029),
so meta/release is the only label that plans it.

  <default-channel: dev>     releases__stable_is_promoted 0.66.0       ->  true
  <default-channel: dev>     releases__stable_is_promoted 0.66.0-rc.1  ->  false
  <default-channel: stable>  releases__stable_is_promoted 0.66.0       ->  false

### `releases__tip_stands_at`

Prints true when the tip holds exactly what tag $1 holds, compared by tree,
so a promotion's own empty commit on top of the tag still stands at it.

### `releases__release_publish`

Creates the forge release for the tag recorded in the manifest, attaching
the files the artifacts file $1 names when one is given.

Usage: releases__release_publish [artifacts_file]

### `releases__release_recorded_tag`

Prints the tag that records the manifest's latest version, in whichever form
the repository wrote it, and fails naming the version when no tag does: a
publish has nothing to release until the version is tagged.

  releases__release_recorded_tag  ->  v0.18.2

Usage: releases__release_recorded_tag

### `releases__release_prepared`

Prints true once releases__release_prepare has pushed a release in this process, false
until then.

### `releases__assert_default_branch_ci`

CI containment: releases__release_prepare pushes to the default branch, so in CI it may
only run from a pipeline on that branch. Any other ref reaching here is a
misrouted pipeline (an api/web-source trigger on a feature branch, or a
rules regression) and the only safe response is a hard refusal. Outside CI
(no CI variable), local/manual use is untouched.

### `releases__cut_release`

Lands the release for version $1 on the default branch, re-resolving and
retrying up to RELEASE_PUSH_ATTEMPTS times when concurrent merges move the
branch under the push. Records that a release was pushed for
releases__release_prepared.

Each attempt reads what the tip already holds (releases__tip_state) and does the rest:
nothing for a tagged version, the tag alone for a recorded one, the whole
release otherwise.

Returns 0 on a push or a clean no-op (the version is already tagged, or a
concurrent run already cut it); exits non-zero once the attempts are exhausted
or re-planning fails.

### `releases__skip_tagged`

The tagged arm: version $1 is already released, so there is nothing to do but
say so.

### `releases__tag_recorded_tip`

The recorded arm: the tip's manifest already holds version $1, so only the
ecosystems' files (if they lag) and the tag are missing. The tip is committed
only when their sync changed it.

### `releases__cut_fresh_release`

The unreleased arm: the usual release. Manifest and the ecosystems' files
synced, one commit naming the merge requests, and the tag on it.

### `releases__prepare__rewrite`

The rewritten arm: the record at the tip is rewritten in place to hold
version $1, the same parent and the same tree outside the release files, and
the tag lands on it (ADR 000034). A climb takes this arm for every rung it
earns above dev, so the line gains no commit per rung.

### `releases__tip_state`

Prints what the default branch's tip already holds for version $1:

  tagged      a tag records it, in either form; the release is done
  recorded    manifest.json holds it but no tag does
  unreleased  neither, which is the usual case after a merge

  releases__tip_state 1.2.3  ->  unreleased

Usage: releases__tip_state <version>

### `releases__bump_flag`

Map RELEASE_BUMP onto a cli/git-bump flag; "auto"/empty stays label-driven.

### `releases__plan_version`

Echoes the version to release on stdout, or nothing when no bump is due.

  releases__plan_version [fresh]

A forced RELEASE_BUMP (major/minor/...) drives cli/git-bump directly with that
bump type. Otherwise the version is planned from the labels of the code reviews
merged since the last tag: in CI the first pass trusts the PLANNED_VERSION an
earlier job computed when one is set, while "fresh" -- used on a push retry,
after the branch moved -- always re-plans inline via cli/plan-version, so a
concurrent release that already consumed those labels collapses to an empty
result rather than cutting a duplicate. The picked version is validated
against existing tags via cli/git-bump --from-plan.

Returns non-zero only on a hard planning failure (a contradictory-labels exit or
an invalid picked version), which releases__release_prepare surfaces as a red pipeline.

### `releases__resync_onto_default_branch`

Re-resolves the version to release against the current tip of the default
branch, for use after a rejected push. Echoes that version, or nothing when a
concurrent release has already cut it. Non-zero on a fetch/reset or planning
failure.

### `releases__sync_forge_labels`

*Undocumented.*

### `releases__sync_manifest`

*Undocumented.*

### `releases__release_refs`

Prints the references of the merge requests this release covers, in the
forge's own spelling, comma-separated: every code review merged into the
default branch since the nearest tag the checkout reaches, which on the trunk
is the last release cut from it. A release above dev sits on a record off the
trunk (ADR 000044) and does not bound the window.

  releases__release_refs  ->  !12, !15

Usage: releases__release_refs

### `releases__release_commit_message`

Prints the release commit's message: the version, the merge requests it
covers when there are any, and the trailer that marks the commit as the
record of that version, which a reader of the line tells the record by
(lib/releases/record.sh). The message asks the forge for nothing: the tag
points at this commit, so a skip marker here would hold back the tag's run
along with the branch's. Keeping the branch push quiet is releases__push_release_commit's.

  releases__release_commit_message 1.2.3  ->  chore: release 1.2.3 (!12, !15)
                                    <blank line>
                                    Release-Record: 1.2.3

Usage: releases__release_commit_message <version>

### `releases__prepare__commit_subject`

Prints the release commit's subject: the version, and the merge requests it
covers when there are any.

  releases__prepare__commit_subject 1.2.3  ->  chore: release 1.2.3 (!12, !15)

Usage: releases__prepare__commit_subject <version>

### `releases__release_files_changed`

Prints true when the release files differ from the tip, which is to say the
sync wrote something the tip does not already record.

### `releases__commit_release`

Commits the synced files as the release of version $1: exactly the release
files, so whatever the job left untracked in the tree stays out.

### `releases__commit_if_changed`

Commits the release files for version $1 when the tip does not already record
them; a tip that does is left as it is.

### `releases__prepare__amend`

Rewrites the record at the tip as the release of version $1: the same
parent, the release files as the sync left them, and a message naming $1 and
the merge requests it covers. Exactly the release files, as releases__commit_release
commits them, so whatever the job left untracked in the tree stays out.

### `releases__tag_tip`

Tags the tip with version $1 itself: bare, the same string manifest.json
holds. Readers accept either form (versions__tag_for_version), so a repository with
v-prefixed history keeps resolving.

### `releases__release_line`

Prints the branch a release lands on: the one the pipeline names, and the
branch origin points its HEAD at when no pipeline does, so a release cut by
hand lands where one cut in CI does.

  releases__release_line  ->  main

Usage: releases__release_line

### `releases__push_release`

Pushes the release: the commit to the default branch first, then the tag $1
on its own. Non-zero when either push is rejected. A rejected branch push
pushes no tag, so no orphan tag is left behind; a commit that landed without
its tag is the recorded tip the next attempt tags (releases__tip_state).

### `releases__push_release_commit`

Pushes the release commit to the default branch, asking the forge to run
nothing for it: the commit only records a version, and the run that matters
is the tag's. The request travels with this push alone, as the options
forge__no_run_push_options names, so it reaches the branch and never the tag.
Non-zero when the push is rejected.

### `releases__prepare__push_rewrite`

Pushes the rewritten record over the release line under a lease on
<previous>, the commit the line stood at when the record was read, asking
the forge to run nothing for it as releases__push_release_commit does. The lease fails
when a merge landed on the line since: non-zero then, the line left as that
merge made it, and nothing of the rewrite reaches the forge.

Usage: releases__prepare__push_rewrite <previous>

### `releases__push_release_tag`

Pushes the tag $1 on its own, so the forge runs the tag's pipeline. Non-zero
when the push is rejected.

## Private functions

- `__releases__review_ref`
- `__releases__push_option_flag`

## Constants and variables

### `__releases__TIP` (private constant)

What the default branch's tip can already hold for a version; releases__tip_state
answers one of these and releases__cut_release dispatches on it.

### `__releases__PREPARED` (private constant)

True once releases__release_prepare has pushed a release, so a caller running both
phases knows whether there is anything to publish.

