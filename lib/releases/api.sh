#!/bin/sh

:<<'DOC'
API for generating release notes from git history and PR metadata.
Reads .forgejo/releases.json to determine grouping and formatting.
Falls back to shellops's default config if the consumer doesn't provide one.
DOC

__releases_api__CONFIG_FILE="$PROJ/.forgejo/releases.json"
__releases_api__DEFAULT_CONFIG="$SHELLOPS_DIR/schema/releases.default.json"

load_release_config() {
  if [ -f "$__releases_api__CONFIG_FILE" ]; then
    cat "$__releases_api__CONFIG_FILE"
  else
    warn "No releases.json found at $__releases_api__CONFIG_FILE — using default"
    cat "$__releases_api__DEFAULT_CONFIG"
  fi
}

# ==========================================================================
# PR Metadata
# ==========================================================================

:<<'DOC'
Fetches PR metadata from Codeberg for each commit that references a PR number.

Usage: fetch_pr_metadata "\$commits_json" "\$token"

  commits_json: JSON array of {hash, message, pr_number} from list_commits
  token: Codeberg API token

  Returns a JSON array of {pr_number, title, author, labels} objects.
DOC
fetch_pr_metadata() {
  __fetch_pr_metadata__pr_numbers="$(@pluck "$1" '.pr_number')"
  __fetch_pr_metadata__pr_numbers="$(@filter "$__fetch_pr_metadata__pr_numbers" '. != null')"
  @map fetch_pull_request "$__fetch_pr_metadata__pr_numbers" "$2"
}

fetch_pull_request() {
  __fetch_pull_request__pr_number="$1"
  __fetch_pull_request__token="$2"

  if ! @defined "$__fetch_pull_request__pr_number"; then
    echo "null"
    return
  fi

  __fetch_pull_request__pr_data="$(forge_get_pull_request "$(@obj \
    '.pr_number' "$__fetch_pull_request__pr_number" \
    '.token' "$__fetch_pull_request__token"
  )")"

  __fetch_pull_request__title="$(@get "$__fetch_pull_request__pr_data" '.title')"
  __fetch_pull_request__author="$(@get "$__fetch_pull_request__pr_data" '.user.login')"
  __fetch_pull_request__labels="$(@pluck "$(@get "$__fetch_pull_request__pr_data" '.labels')" '.name')"

  @obj \
    '.pr_number' "$__fetch_pull_request__pr_number" \
    '.title' "$__fetch_pull_request__title" \
    '.author' "$__fetch_pull_request__author" \
    '.labels' "$__fetch_pull_request__labels"
}

# ==========================================================================
# Grouping
# ==========================================================================

:<<'DOC'
Groups PR entries by the priority-ordered groups defined in releases.json.

Usage: group_prs "\$prs_json"

  First matching group wins (top-to-bottom priority).
  Labels that placed the PR into a group are stripped from inline display.
  PRs with skip labels are excluded entirely.

  Returns a JSON object keyed by group header, each value an array of entries:
    {
      "Impact": [{"title":"...","pr_number":"1","author":"...","labels":[...],"inline_labels":[...]}],
      "Development": [],
      ...
    }
DOC
group_prs() {
  __group_prs__config="$(load_release_config)"
  __group_prs__groups="$(@get "$__group_prs__config" '.groups')"
  __group_prs__skip_labels="$(@get "$__group_prs__config" '.skip')"
  __group_prs__default_group="$(@get "$__group_prs__config" '.default_group')"

  __group_prs__grouped="$(create_empty_groups "$__group_prs__groups" "$__group_prs__default_group")"
  @reduce __releases_api__classify_pr \
    "$1" \
    "$__group_prs__grouped" \
    "$__group_prs__groups" "$__group_prs__skip_labels" "$__group_prs__default_group"
}

__releases_api__classify_pr() {
  __releases_api__classify_pr__grouped="$1"
  __releases_api__classify_pr__pr="$2"
  __releases_api__classify_pr__groups="$3"
  __releases_api__classify_pr__skip_labels="$4"
  __releases_api__classify_pr__default_group="$5"

  __releases_api__classify_pr__pr_labels="$(@get "$__releases_api__classify_pr__pr" '.labels')"

  if should_skip_pr "$__releases_api__classify_pr__pr_labels" "$__releases_api__classify_pr__skip_labels"; then
    echo "$__releases_api__classify_pr__grouped"
    return
  fi

  __releases_api__classify_pr__match="$(find_matching_group "$__releases_api__classify_pr__pr_labels" "$__releases_api__classify_pr__groups")"
  __releases_api__classify_pr__matched_header="$(@get "$__releases_api__classify_pr__match" '.header')"
  __releases_api__classify_pr__matched_labels="$(@get "$__releases_api__classify_pr__match" '.labels')"

  if ! @defined "$__releases_api__classify_pr__matched_header"; then
    __releases_api__classify_pr__matched_header="$__releases_api__classify_pr__default_group"
    __releases_api__classify_pr__matched_labels="$(@arr)"
  fi

  __releases_api__classify_pr__inline_labels="$(
    get_inline_labels "$__releases_api__classify_pr__pr_labels" "$__releases_api__classify_pr__matched_labels" "$__releases_api__classify_pr__skip_labels"
  )"

  __releases_api__classify_pr__pr="$(@set "$__releases_api__classify_pr__pr" '.inline_labels' "$__releases_api__classify_pr__inline_labels")"

  @push "$__releases_api__classify_pr__grouped" "$__releases_api__classify_pr__matched_header" "$__releases_api__classify_pr__pr"
}

create_empty_groups() {
  __create_empty_groups__buckets="$(@reduce __releases_api__add_empty_bucket "$1" "$(@obj)")"
  @set "$__create_empty_groups__buckets" "$2" "$(@arr)"
}

__releases_api__add_empty_bucket() {
  __releases_api__add_empty_bucket__header="$(@get "$2" '.header')"
  @set "$1" "$__releases_api__add_empty_bucket__header" "$(@arr)"
}

find_matching_group() {
  @find __releases_api__has_matching_labels "$2" "$1"
}

__releases_api__has_matching_labels() {
  __releases_api__has_matching_labels__group_labels="$(@get "$1" '.labels')"
  [ "$(@len "$(@intersect "$2" "$__releases_api__has_matching_labels__group_labels")")" -gt 0 ]
}

:<<'DOC'
Returns the PR's labels minus those used for grouping or skipping.
These are displayed inline in the release note bullet point.

Usage: get_inline_labels "\$pr_labels" "\$matched_labels" "\$skip_labels"

  Given pr_labels=["breaking","godot","skip-changelog"],
        matched_labels=["breaking"], skip_labels=["skip-changelog"]
  Returns: ["godot"]
DOC
get_inline_labels() {
  __get_inline_labels__exclude="$(@concat "$2" "$3")"
  @difference "$1" "$__get_inline_labels__exclude"
}

should_skip_pr() {
  [ "$(@len "$(@intersect "$1" "$2")")" -gt 0 ]
}

# ==========================================================================
# Rendering
# ==========================================================================

:<<'DOC'
Builds a markdown document (JSON array of lines) from grouped PR entries.

Usage: build_release_doc "\$grouped_json" "\$date_string"

  grouped_json: output of group_prs
  date_string: formatted release date

  Returns a JSON array suitable for markdown_render.
DOC
build_release_doc() {
  __build_release_doc__grouped="$1"
  __build_release_doc__date_string="$2"

  __build_release_doc__config="$(load_release_config)"
  __build_release_doc__groups="$(@get "$__build_release_doc__config" '.groups')"

  __build_release_doc__doc="$(@arr)"
  __build_release_doc__doc="$(markdown_line "$__build_release_doc__doc" "Released on $__build_release_doc__date_string")"
  __build_release_doc__doc="$(markdown_nl "$__build_release_doc__doc")"

  @reduce __releases_api__render_group "$__build_release_doc__groups" "$__build_release_doc__doc" "$__build_release_doc__grouped"
}

__releases_api__render_group() {
  __releases_api__render_group__doc="$1"
  __releases_api__render_group__group="$2"
  __releases_api__render_group__grouped="$3"

  __releases_api__render_group__header="$(@get "$__releases_api__render_group__group" '.header')"
  __releases_api__render_group__entries="$(@get "$__releases_api__render_group__grouped" "$__releases_api__render_group__header")"

  if [ "$(@len "$__releases_api__render_group__entries")" -eq 0 ]; then
    echo "$__releases_api__render_group__doc"
    return
  fi

  __releases_api__render_group__doc="$(markdown_h2 "$__releases_api__render_group__doc" "$__releases_api__render_group__header")"
  __releases_api__render_group__doc="$(@reduce __releases_api__render_bullet "$__releases_api__render_group__entries" "$__releases_api__render_group__doc")"
  markdown_nl "$__releases_api__render_group__doc"
}

__releases_api__render_bullet() {
  markdown_bullet "$1" "$(format_bullet "$2")"
}

format_bullet() {
  __format_bullet__entry="$1"
  # shellcheck disable=SC2016
  __format_bullet__label_template='"`\(.)`"'

  __format_bullet__title="$(@get "$__format_bullet__entry" '.title')"
  __format_bullet__pr_number="$(@get "$__format_bullet__entry" '.pr_number')"
  __format_bullet__author="$(@get "$__format_bullet__entry" '.author')"
  __format_bullet__inline_labels="$(@get "$__format_bullet__entry" '.inline_labels')"

  __format_bullet__prefix="$(@join "$__format_bullet__inline_labels" " " "$__format_bullet__label_template")"
  echo "${__format_bullet__prefix:+$__format_bullet__prefix }${__format_bullet__title} (#${__format_bullet__pr_number}) @${__format_bullet__author}"
}
