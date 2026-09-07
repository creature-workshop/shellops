#!/bin/sh

:<<'DOC'
Common base for the forge adaptors (the bottom of the forge "sandwich"):

  lib/forge/api.sh        facade  -- forge_* dispatchers + selector (top)
  lib/{forgejo,gitlab}/   adaptor -- <forge>_* implementations (middle)
  lib/forge/base.sh       base    -- shared contract + option shapes (here)

This layer knows nothing about which forge is selected. It holds the pieces
that are identical across adaptors so they are written once:

  - The option constructors (forge_new_*_options). These return a JSON blob
    of defaults that callers populate with @set before invoking an
    operation. The shape is a *superset* across forges: a backend ignores
    the keys it has no use for, so a single constructor serves every backend.

Adaptor contract -- every lib/<forge>/api.sh must implement these namespaced
functions, which the facade dispatches to as forge_<op>:

  <forge>_api_base
  <forge>_create_release        <forge>_upload_artifact
  <forge>_get_review      <forge>_create_review
  <forge>_list_comments         <forge>_create_comment
  <forge>_list_review_comments      <forge>_create_review_comment
  <forge>_list_labels           <forge>_create_label        <forge>_edit_label
  <forge>_list_org_repos        <forge>_get_raw_file
  <forge>_merged_reviews_since  <forge>_default_branch
  <forge>_code_review_refs      <forge>_current_review
  <forge>_review_labels         <forge>_pushed_range
  <forge>_reviews_awaiting_author
  <forge>_request_review        <forge>_review_merge_command

Some of them answer with nothing at all where the question has no answer, and
that emptiness is a real answer rather than a failure: exit status is reserved
for failure, so a caller reads them through a bare assignment, which carries the
substitution's status and still aborts under set -e if the lookup genuinely
breaks.

  review="$(forge_current_review)"
  [ -n "$review" ] || ...    # no review, not an error

Returns:
  <forge>_merged_reviews_since "$since" "$branch"
      A JSON array of the code reviews merged into <branch> at or after the ISO
      timestamp <since>, each shaped {iid, merged_at, labels:[title...]}. An
      empty <since> means "from genesis".
  <forge>_list_review_comments
      A code review's comments oldest first. The forges disagree on default
      order, so each adaptor asks for this one: which comment came first is a
      question about the review, not the backend.
  <forge>_current_review
      The iid of the code review the CI run is building, and nothing when it is
      building a branch instead.
  <forge>_review_labels
      The labels of that code review as a struct array of label names, empty
      when it carries none. Call it only where <forge>_current_review named one.
  <forge>_default_branch
      The repository's default branch: the release line.
  <forge>_code_review_refs "$commit_text"
      The code review numbers (pull/merge request iids) the given commit-message
      text refers to, one per line, per the forge's own reference convention.
  <forge>_pushed_range
      The commit range the run was triggered for, as <before>..<after>, and
      nothing when the runner reports no baseline -- a first push, where the
      pushed-from commit does not exist. What to read instead of a range that
      was never pushed is the caller's policy: a forge knows what its runner
      told it and nothing more.
  <forge>_reviews_awaiting_author "$options"
      The open, unmerged code reviews that are waiting on their author: a
      reviewer asked for changes and has not been asked to look again. Each is
      shaped {iid, url, branch, draft, reviewers:[username...]}, listing only the
      reviewers in that state; a review with none of them is left out. An empty
      .branch selects every open review in the project.
  <forge>_request_review "$options"
      Hands a code review (.review_number) back to a reviewer (.reviewer), which is
      what takes it out of <forge>_reviews_awaiting_author. Each forge spells this
      its own way, so it belongs to the adaptor.
  <forge>_mention "$username"
      The username as a mention in the forge's own markup, the spelling that
      makes the forge notify that user.

Adaptors source this file so their direct callers (e.g. a CLI pinned to one
backend) also get the option constructors.
DOC

import "$SHELLOPS_DIR/lib/manifest/api.sh"

# Both forges spell "there was no previous commit" as an all-zero SHA in the
# variable they push it through, so the adaptors read it from here.
__forge_base__NULL_SHA="0000000000000000000000000000000000000000"

:<<'DOC'
Assembles the range an adaptor read out of its own variables, for adaptors
implementing <forge>_pushed_range. Prints nothing when <before> is absent or the
all-zero SHA, which is the contract's "no baseline".

Usage: __forge_base__range "$before" "$after"
DOC
__forge_base__range() {
  if [ -z "$1" ] || [ "$1" = "$__forge_base__NULL_SHA" ]; then
    return 0
  fi

  printf '%s..%s\n' "$1" "$2"
}

:<<'DOC'
Copies a caller's request budget -- .max_time and .retries -- out of an options
blob and onto the HTTP options an adaptor is about to send.

The http layer escalates timeouts across three attempts, which is right for CI
and wrong for anything a person is waiting on: a caller that must answer inside
a fixed window, or not at all, sets its own ceiling and gets a fast failure
instead of a slow one. A key the options blob leaves empty is not copied, so the
http defaults stand where no ceiling was asked for.

Usage: __forge_base__with_budget "$http_opts" "$options"
DOC
__forge_base__with_budget() {
  @patch "$1" \
    '.max_time' "$(@get "$2" '.max_time' '')" \
    '.retries'  "$(@get "$2" '.retries' '')"
}

:<<'DOC'
Default release options populated with owner/repo from manifest.json.

The .ref key is the commit or branch the release targets.

Usage: forge_new_release_options
DOC
forge_new_release_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.tag_name'   "" \
    '.name'       "" \
    '.body'       "" \
    '.prerelease' false \
    '.ref'        "" \
    '.token'      ""
}

:<<'DOC'
Default release-asset upload options populated with owner/repo from
manifest.json.

The .tag_name key identifies the release by tag; .link_type is the uploaded
asset's link type.

Usage: forge_new_upload_options
DOC
forge_new_upload_options() {
  @obj \
    '.owner'      "$(manifest_get org)" \
    '.repo'       "$(manifest_get repo)" \
    '.release_id' "" \
    '.tag_name'   "" \
    '.filename'   "" \
    '.filepath'   "" \
    '.link_type'  "other" \
    '.token'      ""
}

:<<'DOC'
Default code-review (Forgejo: pull-request, GitLab: merge-request) options
populated with owner/repo from manifest.json.

Usage: forge_new_review_options
DOC
forge_new_review_options() {
  @obj \
    '.owner'     "$(manifest_get org)" \
    '.repo'      "$(manifest_get repo)" \
    '.title'     "" \
    '.head'      "" \
    '.base'      "main" \
    '.body'      "" \
    '.assignees' "$(@arr)" \
    '.labels'    "$(@arr)" \
    '.token'     ""
}

:<<'DOC'
Default label options populated with owner/repo from manifest.json.

Usage: forge_new_label_options
DOC
forge_new_label_options() {
  @obj \
    '.owner' "$(manifest_get org)" \
    '.repo'  "$(manifest_get repo)" \
    '.token' ""
}

:<<'DOC'
Default org options for project discovery.

Usage: forge_new_org_options
DOC
forge_new_org_options() {
  @obj \
    '.org'   "$(manifest_get org)" \
    '.token' ""
}

:<<'DOC'
Default review-state options populated with owner/repo from manifest.json.

The .branch key scopes a lookup to one source branch and selects every open code
review when left empty. The .review_number and .reviewer keys name the code review
to hand back and the reviewer to hand it to. The .max_time and .retries keys cap
the request budget (see __forge_base__with_budget).

Usage: forge_new_review_options
DOC
forge_new_review_options() {
  @obj \
    '.owner'     "$(manifest_get org)" \
    '.repo'      "$(manifest_get repo)" \
    '.branch'    "" \
    '.review_number' "" \
    '.reviewer'  "" \
    '.max_time'  "" \
    '.retries'   "" \
    '.token'     ""
}
