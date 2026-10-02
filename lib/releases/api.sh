#!/bin/sh

import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/markdown/api.sh"

:<<'MODULE'
API for generating release notes from git history and code-review metadata.
Reads .forgejo/releases.json to determine grouping and formatting.
Falls back to shellops's default config if the consumer doesn't provide one.
MODULE

__releases__CONFIG_FILE="$PROJ/.forgejo/releases.json"
__releases__DEFAULT_CONFIG="$SHELLOPS_DIR/schema/releases.default.json"

releases__load_release_config() {
  if [ -f "$__releases__CONFIG_FILE" ]; then
    cat "$__releases__CONFIG_FILE"
  else
    warn "No releases.json found at $__releases__CONFIG_FILE — using default"
    cat "$__releases__DEFAULT_CONFIG"
  fi
}

:<<'PUB_FUN'
Reads each review in <review_numbers> off the forge.

Usage: releases__fetch_review_metadata "\$review_numbers" "\$token"

  review_numbers: struct array of review numbers, as releases__reviews_named prints them
  token: forge API token

  Returns a JSON array of {review_number, title, author, labels} objects.
PUB_FUN
releases__fetch_review_metadata() {
  @map releases__fetch_review "$1" "$2"
}

:<<'PUB_FUN'
Reads one review off the forge as {review_number, title, author, labels};
null for a review number that is empty or null. <review_number> may arrive
as a struct array's element, still JSON-quoted, or as bare text.

Usage: releases__fetch_review <review_number> <token>
PUB_FUN
releases__fetch_review() {
  __releases__fetch_review__review_number="$(@unwrap "$1")"
  __releases__fetch_review__token="$2"

  if ! @defined "$__releases__fetch_review__review_number"; then
    echo "null"
    return
  fi

  __releases__fetch_review__review="$(forge__get_review "$(@obj \
    '.review_number' "$__releases__fetch_review__review_number" \
    '.token' "$__releases__fetch_review__token"
  )")"

  @let "$__releases__fetch_review__review" __releases__fetch_review__ title labels
  __releases__fetch_review__author="$(@get "$__releases__fetch_review__review" '.user.login')"
  __releases__fetch_review__labels="$(@pluck "$__releases__fetch_review__labels" '.name')"

  @obj \
    '.review_number' "$__releases__fetch_review__review_number" \
    '.title' "$__releases__fetch_review__title" \
    '.author' "$__releases__fetch_review__author" \
    '.labels' "$__releases__fetch_review__labels"
  __releases__fetch_review__status=$?
  @unlet __releases__fetch_review__ title labels
  return "$__releases__fetch_review__status"
}

:<<'PUB_FUN'
Groups review entries by the priority-ordered groups defined in releases.json.

Usage: releases__group_prs "\$prs_json"

  First matching group wins (top-to-bottom priority).
  Labels that placed the review into a group are stripped from inline display.
  PRs with skip labels are excluded entirely.

  Returns a JSON object keyed by group header, each value an array of entries:
    {
      "Impact": [{"title":"...","review_number":"1","author":"...","labels":[...],"inline_labels":[...]}],
      "Development": [],
      ...
    }
PUB_FUN
releases__group_prs() {
  __releases__group_prs__config="$(releases__load_release_config)"
  @let "$__releases__group_prs__config" __releases__group_prs__ groups skip default_group

  __releases__group_prs__grouped="$(releases__create_empty_groups "$__releases__group_prs__groups" "$__releases__group_prs__default_group")"
  @reduce __releases__classify_pr \
    "$1" \
    "$__releases__group_prs__grouped" \
    "$__releases__group_prs__groups" "$__releases__group_prs__skip" "$__releases__group_prs__default_group"
  __releases__group_prs__status=$?
  @unlet __releases__group_prs__ groups skip default_group
  return "$__releases__group_prs__status"
}

__releases__classify_pr() {
  __releases__classify_pr__grouped="$1"
  __releases__classify_pr__pr="$2"
  __releases__classify_pr__groups="$3"
  __releases__classify_pr__skip_labels="$4"
  __releases__classify_pr__default_group="$5"

  __releases__classify_pr__pr_labels="$(@get "$__releases__classify_pr__pr" '.labels')"

  if @is_true "$(releases__should_skip_pr "$__releases__classify_pr__pr_labels" "$__releases__classify_pr__skip_labels")"; then
    echo "$__releases__classify_pr__grouped"
    return
  fi

  __releases__classify_pr__match="$(releases__find_matching_group "$__releases__classify_pr__pr_labels" "$__releases__classify_pr__groups")"
  @let "$__releases__classify_pr__match" __releases__classify_pr__ header labels
  __releases__classify_pr__matched_header="$__releases__classify_pr__header"
  __releases__classify_pr__matched_labels="$__releases__classify_pr__labels"
  @unlet __releases__classify_pr__ header labels

  if ! @defined "$__releases__classify_pr__matched_header"; then
    __releases__classify_pr__matched_header="$__releases__classify_pr__default_group"
    __releases__classify_pr__matched_labels="$(@arr)"
  fi

  __releases__classify_pr__inline_labels="$(
    releases__get_inline_labels "$__releases__classify_pr__pr_labels" "$__releases__classify_pr__matched_labels" "$__releases__classify_pr__skip_labels"
  )"

  __releases__classify_pr__pr="$(@set "$__releases__classify_pr__pr" '.inline_labels' "$__releases__classify_pr__inline_labels")"

  @push "$__releases__classify_pr__grouped" "$__releases__classify_pr__matched_header" "$__releases__classify_pr__pr"
}

releases__create_empty_groups() {
  __releases__create_empty_groups__buckets="$(@reduce __releases__add_empty_bucket "$1" "$(@obj)")"
  @set "$__releases__create_empty_groups__buckets" "$2" "$(@arr)"
}

__releases__add_empty_bucket() {
  __releases__add_empty_bucket__header="$(@get "$2" '.header')"
  @set "$1" "$__releases__add_empty_bucket__header" "$(@arr)"
}

releases__find_matching_group() {
  @find __releases__has_matching_labels "$2" "$1"
}

__releases__has_matching_labels() {
  __releases__has_matching_labels__group_labels="$(@get "$1" '.labels')"
  [ "$(@len "$(@intersect "$2" "$__releases__has_matching_labels__group_labels")")" -gt 0 ]
}

:<<'PUB_FUN'
Returns the PR's labels minus those used for grouping or skipping.
These are displayed inline in the release note bullet point.

Usage: releases__get_inline_labels "\$pr_labels" "\$matched_labels" "\$skip_labels"

  Given pr_labels=["breaking","godot","skip-changelog"],
        matched_labels=["breaking"], skip_labels=["skip-changelog"]
  Returns: ["godot"]
PUB_FUN
releases__get_inline_labels() {
  __releases__get_inline_labels__exclude="$(@concat "$2" "$3")"
  @difference "$1" "$__releases__get_inline_labels__exclude"
}

:<<'PUB_FUN'
Prints the struct boolean for whether a PR's labels <pr_labels> share an
element with <skip_labels>.

Usage: if @is_true "$(releases__should_skip_pr "$pr_labels" "$skip_labels")"; then ... fi
PUB_FUN
releases__should_skip_pr() {
  @succeeds [ "$(@len "$(@intersect "$1" "$2")")" -gt 0 ]
}

:<<'PUB_FUN'
Builds a markdown document (JSON array of lines) from grouped review entries.

Usage: releases__build_release_doc "\$grouped_json" "\$date_string"

  grouped_json: output of releases__group_prs
  date_string: formatted release date

  Returns a JSON array suitable for markdown__render.
PUB_FUN
releases__build_release_doc() {
  __releases__build_release_doc__grouped="$1"
  __releases__build_release_doc__date_string="$2"

  __releases__build_release_doc__config="$(releases__load_release_config)"
  __releases__build_release_doc__groups="$(@get "$__releases__build_release_doc__config" '.groups')"

  __releases__build_release_doc__doc="$(@arr)"
  __releases__build_release_doc__doc="$(markdown__line "$__releases__build_release_doc__doc" "Released on $__releases__build_release_doc__date_string")"
  __releases__build_release_doc__doc="$(markdown__nl "$__releases__build_release_doc__doc")"

  @reduce __releases__render_group "$__releases__build_release_doc__groups" "$__releases__build_release_doc__doc" "$__releases__build_release_doc__grouped"
}

__releases__render_group() {
  __releases__render_group__doc="$1"
  __releases__render_group__group="$2"
  __releases__render_group__grouped="$3"

  __releases__render_group__header="$(@get "$__releases__render_group__group" '.header')"
  __releases__render_group__entries="$(@get "$__releases__render_group__grouped" "$__releases__render_group__header")"

  if [ "$(@len "$__releases__render_group__entries")" -eq 0 ]; then
    echo "$__releases__render_group__doc"
    return
  fi

  __releases__render_group__doc="$(markdown__h2 "$__releases__render_group__doc" "$__releases__render_group__header")"
  __releases__render_group__doc="$(@reduce __releases__render_bullet "$__releases__render_group__entries" "$__releases__render_group__doc")"
  markdown__nl "$__releases__render_group__doc"
}

__releases__render_bullet() {
  markdown__bullet "$1" "$(releases__format_bullet "$2")"
}

:<<'PUB_FUN'
Prints one review as its release-notes bullet: the inline labels, the title,
the review reference spelled the way the forge on the run writes it, and the
author.

  releases__format_bullet '{"title":"Fix crash","review_number":"42","author":"dev","inline_labels":["godot"]}'
    ->  `godot` Fix crash (!42) @dev      on GitLab
    ->  `godot` Fix crash (#42) @dev      on Forgejo or GitHub

Usage: releases__format_bullet <entry>
PUB_FUN
releases__format_bullet() {
  __releases__format_bullet__entry="$1"
  # shellcheck disable=SC2016
  __releases__format_bullet__label_template='"`\(.)`"'

  @let "$__releases__format_bullet__entry" __releases__format_bullet__ title review_number author inline_labels

  __releases__format_bullet__prefix="$(@join "$__releases__format_bullet__inline_labels" " " "$__releases__format_bullet__label_template")"
  __releases__format_bullet__ref="$(forge__review_ref "$__releases__format_bullet__review_number")"
  echo "${__releases__format_bullet__prefix:+$__releases__format_bullet__prefix }${__releases__format_bullet__title} (${__releases__format_bullet__ref}) @${__releases__format_bullet__author}"
  @unlet __releases__format_bullet__ title review_number author inline_labels
}
