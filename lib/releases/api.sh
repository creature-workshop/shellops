#!/bin/sh

import "$SHELLOPS_DIR/lib/areas/api.sh"
import "$SHELLOPS_DIR/lib/forge/api.sh"
import "$SHELLOPS_DIR/lib/markdown/api.sh"
import "$SHELLOPS_DIR/lib/releases/_areas.sh"
import "$SHELLOPS_DIR/lib/self/config.sh"

:<<'MODULE'
API for generating release notes from git history and code-review metadata.
The notes have a header for each type/ label by default. A repository
changes that in .ops/config/releases.yaml, where it merges types under one
header, changes a header, or adds groups for its own labels.
MODULE

# CONST: The root of the repository whose release notes config is read.
__releases__CONFIG_ROOT="$PROJ"

# CONST: The release notes config every repository starts from.
__releases__DEFAULT_CONFIG="$SHELLOPS_DIR/schema/releases.default.json"

:<<'PUB_FUN'
Prints the grouping of the release notes: the default grouping, with the
repository's config merged over it when the repository has one.

  releases__load_release_config
    ->  {"groups": [{"header": "Features", "labels": ["type/feature"]}, ...], "skip": [...], "default_group": "Other"}
PUB_FUN
releases__load_release_config() {
  __releases__load_release_config__default="$(cat "$__releases__DEFAULT_CONFIG")" || return 1
  __releases__load_release_config__present="$(self__config__present releases "$__releases__CONFIG_ROOT")"
  if ! @is_true "$__releases__load_release_config__present"; then
    println "$__releases__load_release_config__default"
    return 0
  fi

  __releases__load_release_config__own="$(self__config__load releases "$__releases__CONFIG_ROOT")" || return 1
  @run_awk __releases__load_release_config__out \
    "$SHELLOPS_DIR/lib/releases/merge_config.awk" \
    "$__releases__load_release_config__default" \
    --with "$__releases__load_release_config__own" \
    || return 1

  println "$__releases__load_release_config__out"
}

:<<'PUB_FUN'
Reads each review in <review_numbers> off the forge.

Usage: releases__fetch_review_metadata "\$review_numbers" "\$token"

  review_numbers: struct array of review numbers, as releases__reviews_named prints them
  token: forge API token

  Returns a JSON array of {review_number, title, author, labels} objects.
PUB_FUN
releases__fetch_review_metadata() {
  @map __releases__fetch_review_metadata__out __releases__fetched_review "$1" "$2"
  println "$__releases__fetch_review_metadata__out"
}

:<<'FUN'
@map callback: assigns to the variable $1 what releases__fetch_review prints
for the review number $2, read with the token $3.
FUN
__releases__fetched_review() {
  @copy "$1" "$(releases__fetch_review "$2" "$3")"
}

:<<'PUB_FUN'
Reads one review off the forge as {review_number, title, author, labels};
null for a review number that is empty or null. <review_number> may arrive
as a struct array's element, still JSON-quoted, or as bare text.

Usage: releases__fetch_review <review_number> <token>
PUB_FUN
releases__fetch_review() {
  @unwrap __releases__fetch_review__review_number "$1"
  __releases__fetch_review__token="$2"

  if ! @defined "$__releases__fetch_review__review_number"; then
    echo "null"
    return
  fi

  @obj __releases__fetch_review__options \
    '.review_number' "$__releases__fetch_review__review_number" \
    '.token' "$__releases__fetch_review__token"
  __releases__fetch_review__review="$(forge__get_review "$__releases__fetch_review__options")"

  @let "$__releases__fetch_review__review" __releases__fetch_review__ title labels
  @get __releases__fetch_review__author "$__releases__fetch_review__review" '.user.login'
  @pluck __releases__fetch_review__labels "$__releases__fetch_review__labels" '.name'

  @obj __releases__fetch_review__out \
    '.review_number' "$__releases__fetch_review__review_number" \
    '.title' "$__releases__fetch_review__title" \
    '.author' "$__releases__fetch_review__author" \
    '.labels' "$__releases__fetch_review__labels"
  println "$__releases__fetch_review__out"
  __releases__fetch_review__status=$?
  @unlet __releases__fetch_review__ title labels
  return "$__releases__fetch_review__status"
}

:<<'PUB_FUN'
Groups review entries by the priority-ordered groups of the release notes config.

Usage: releases__group_code_reviews "\$code_reviews"

  First matching group wins (top-to-bottom priority).
  The label that placed a review into its group stays on the review's line.
  Code reviews with skip labels are excluded entirely.

  Returns a JSON object keyed by group header, each value an array of entries:
    {
      "Impact": [{"title":"...","review_number":"1","author":"...","labels":[...],"inline_labels":[...]}],
      "Development": [],
      ...
    }
PUB_FUN
releases__group_code_reviews() {
  __releases__group_code_reviews__config="$(releases__load_release_config)"
  @let "$__releases__group_code_reviews__config" __releases__group_code_reviews__ groups skip default_group

  __releases__group_code_reviews__grouped="$(releases__create_empty_groups "$__releases__group_code_reviews__groups" "$__releases__group_code_reviews__default_group")"
  @reduce __releases__group_code_reviews__out __releases__classify_code_review \
    "$1" \
    "$__releases__group_code_reviews__grouped" \
    "$__releases__group_code_reviews__groups" "$__releases__group_code_reviews__skip" "$__releases__group_code_reviews__default_group"
  println "$__releases__group_code_reviews__out"
  __releases__group_code_reviews__status=$?
  @unlet __releases__group_code_reviews__ groups skip default_group
  return "$__releases__group_code_reviews__status"
}

__releases__classify_code_review() {
  __releases__classify_code_review__grouped="$2"
  __releases__classify_code_review__review="$3"
  __releases__classify_code_review__groups="$4"
  __releases__classify_code_review__skip_labels="$5"
  __releases__classify_code_review__default_group="$6"

  @get __releases__classify_code_review__review_labels "$__releases__classify_code_review__review" '.labels'

  if @is_true "$(releases__should_skip_code_review "$__releases__classify_code_review__review_labels" "$__releases__classify_code_review__skip_labels")"; then
    @copy "$1" "$__releases__classify_code_review__grouped"
    return
  fi

  __releases__classify_code_review__match="$(releases__find_matching_group "$__releases__classify_code_review__review_labels" "$__releases__classify_code_review__groups")"
  @get __releases__classify_code_review__matched_header "$__releases__classify_code_review__match" '.header' ''

  if ! @defined "$__releases__classify_code_review__matched_header"; then
    __releases__classify_code_review__matched_header="$__releases__classify_code_review__default_group"
  fi

  __releases__classify_code_review__inline_labels="$(
    releases__get_inline_labels "$__releases__classify_code_review__review_labels" "$__releases__classify_code_review__skip_labels"
  )"

  @set __releases__classify_code_review__review "$__releases__classify_code_review__review" '.inline_labels' "$__releases__classify_code_review__inline_labels"

  @push "$1" "$__releases__classify_code_review__grouped" "$__releases__classify_code_review__matched_header" "$__releases__classify_code_review__review"
}

releases__create_empty_groups() {
  @obj __releases__create_empty_groups__empty
  @reduce __releases__create_empty_groups__buckets __releases__add_empty_bucket "$1" "$__releases__create_empty_groups__empty"
  @arr __releases__create_empty_groups__no_items
  @set __releases__create_empty_groups__out "$__releases__create_empty_groups__buckets" "$2" "$__releases__create_empty_groups__no_items"
  println "$__releases__create_empty_groups__out"
}

__releases__add_empty_bucket() {
  @get __releases__add_empty_bucket__header "$3" '.header'
  @arr __releases__add_empty_bucket__empty
  @set "$1" "$2" "$__releases__add_empty_bucket__header" "$__releases__add_empty_bucket__empty"
}

releases__find_matching_group() {
  @find __releases__find_matching_group__out __releases__has_matching_labels "$2" "$1"
  println "$__releases__find_matching_group__out"
}

__releases__has_matching_labels() {
  @get __releases__has_matching_labels__group_labels "$1" '.labels'
  @intersect __releases__has_matching_labels__shared "$2" "$__releases__has_matching_labels__group_labels"
  @len __releases__has_matching_labels__count "$__releases__has_matching_labels__shared"
  [ "$__releases__has_matching_labels__count" -gt 0 ]
}

:<<'PUB_FUN'
Returns the labels a release note bullet shows inline: the code review's
labels without the skip labels, without its area labels, which the notes
show as a tree, and without its lane labels (hat/ and role/). A label that
puts the review in a group is shown, so a line under Impact says whether it
is a removal or a breaking change.

Usage: releases__get_inline_labels "\$labels" "\$skip_labels"

  Given labels=["type/removal","godot","skip-changelog","area/lib.forge","hat/platform"],
        skip_labels=["skip-changelog"]
  Returns: ["type/removal","godot"]
PUB_FUN
releases__get_inline_labels() {
  @difference __releases__get_inline_labels__rest "$1" "$2"
  @filter __releases__get_inline_labels__out "$__releases__get_inline_labels__rest" __releases__label_is_shown
  println "$__releases__get_inline_labels__out"
}

: <<'FUN'
A predicate for @filter: answers false in the variable $1 when the label $3
names an area or a lane, and true otherwise.

  __releases__label_is_shown yes 0 '"area/lib.forge"'  ->  yes=false
  __releases__label_is_shown yes 1 '"type/perf"'       ->  yes=true
FUN
__releases__label_is_shown() {
  @get __releases__label_is_shown__label "$3" '.' ''

  case "$__releases__label_is_shown__label" in
    area/*|hat/*|role/*) @false "$1" ;;
    *) @true "$1" ;;
  esac
}

:<<'PUB_FUN'
Prints the struct boolean for whether a code review's labels <labels> share an
element with <skip_labels>.

Usage: if @is_true "$(releases__should_skip_code_review "$labels" "$skip_labels")"; then ... fi
PUB_FUN
releases__should_skip_code_review() {
  @intersect __releases__should_skip_code_review__shared "$1" "$2"
  @len __releases__should_skip_code_review__count "$__releases__should_skip_code_review__shared"
  @succeeds __releases__should_skip_code_review__out [ "$__releases__should_skip_code_review__count" -gt 0 ]
  println "$__releases__should_skip_code_review__out"
}

:<<'PUB_FUN'
Builds a markdown document (JSON array of lines) from grouped review entries:
the date, each group that has entries, and an "Areas affected" section with
the table releases__areas__tree makes for the entries.

Usage: releases__build_release_doc "\$grouped_json" "\$date_string" "\$changed_lines"

  grouped_json: output of releases__group_code_reviews
  date_string: formatted release date
  changed_lines: the lines the release changed, from git__changed_lines

  Returns a JSON array suitable for markdown__render.
PUB_FUN
releases__build_release_doc() {
  __releases__build_release_doc__grouped="$1"
  __releases__build_release_doc__date_string="$2"

  __releases__build_release_doc__config="$(releases__load_release_config)"
  @get __releases__build_release_doc__groups "$__releases__build_release_doc__config" '.groups'

  @arr __releases__build_release_doc__doc
  __releases__build_release_doc__doc="$(markdown__line "$__releases__build_release_doc__doc" "Released on $__releases__build_release_doc__date_string")"
  __releases__build_release_doc__doc="$(markdown__nl "$__releases__build_release_doc__doc")"

  @reduce __releases__build_release_doc__out __releases__render_group "$__releases__build_release_doc__groups" "$__releases__build_release_doc__doc" "$__releases__build_release_doc__grouped"

  @get __releases__build_release_doc__default_group "$__releases__build_release_doc__config" '.default_group' ''
  __releases__with_default_group __releases__build_release_doc__out \
    "$__releases__build_release_doc__out" \
    "$__releases__build_release_doc__groups" \
    "$__releases__build_release_doc__default_group" \
    "$__releases__build_release_doc__grouped"

  __releases__with_areas __releases__build_release_doc__out "$__releases__build_release_doc__out" "$__releases__build_release_doc__grouped" "$3" || return 1
  println "$__releases__build_release_doc__out"
}

: <<'FUN'
Writes into the variable $1 the document $2 with the section of the default
group $4 added, when none of the groups $3 has that header. $5 is the struct
releases__group_code_reviews prints.
FUN
__releases__with_default_group() {
  @find __releases__with_default_group__listed __releases__has_header "$3" "$4"
  @get __releases__with_default_group__header "$__releases__with_default_group__listed" '.header' ''
  if @defined "$__releases__with_default_group__header"; then
    @copy "$1" "$2"
    return 0
  fi

  @obj __releases__with_default_group__group '.header' "$4"
  __releases__render_group "$1" "$2" "$__releases__with_default_group__group" "$5"
}

: <<'FUN'
A predicate for @find: succeeds when the group $1 has the header $2.
FUN
__releases__has_header() {
  @get __releases__has_header__header "$1" '.header' ''
  [ "$__releases__has_header__header" = "$2" ]
}

: <<'FUN'
Answers in the variable $1 with the document $2 and the "Areas affected"
section added for the entries of $3, the struct releases__group_code_reviews
prints: the table of their areas in a code block, with the changed lines $4
counted for each area. The answer is the document as it is when no entry has
an area label.
FUN
__releases__with_areas() {
  __releases__with_areas__doc="$2"
  releases__grouped_entries __releases__with_areas__entries "$3"
  if @empty "$__releases__with_areas__entries"; then
    @copy "$1" "$__releases__with_areas__doc"
    return 0
  fi

  __releases__declared_areas __releases__with_areas__areas || return 1
  releases__areas__tree __releases__with_areas__tree \
    "$__releases__with_areas__entries" \
    "$__releases__with_areas__areas" \
    "$4" \
    || return 1

  if ! @defined "$__releases__with_areas__tree"; then
    @copy "$1" "$__releases__with_areas__doc"
    return 0
  fi

  __releases__with_areas__doc="$(markdown__h2 "$__releases__with_areas__doc" "Areas affected")"
  __releases__with_areas__doc="$(markdown__nl "$__releases__with_areas__doc")"
  __releases__with_areas__doc="$(markdown__code_start "$__releases__with_areas__doc" "")"
  __releases__with_areas__doc="$(markdown__line "$__releases__with_areas__doc" "$__releases__with_areas__tree")"
  __releases__with_areas__doc="$(markdown__code_end "$__releases__with_areas__doc")"
  __releases__with_areas__doc="$(markdown__nl "$__releases__with_areas__doc")"
  @copy "$1" "$__releases__with_areas__doc"
}

: <<'FUN'
Writes into the variable $1 the areas the repository declares, as
areas__compute_areas prints them, and an empty struct when it declares none.
FUN
__releases__declared_areas() {
  __releases__declared_areas__config="$(areas__load_areas_config)" || return 1
  if ! @defined "$__releases__declared_areas__config"; then
    @obj "$1"
    return 0
  fi

  __releases__declared_areas__areas="$(areas__compute_areas "$__releases__declared_areas__config")" || return 1
  @copy "$1" "$__releases__declared_areas__areas"
}

:<<'PUB_FUN'
Answers in the variable <result> with every entry of <grouped>, the struct
releases__group_code_reviews prints, as one struct array, whichever group
each is in.

  releases__grouped_entries entries '{"Impact":[{"title":"a"}],"Support":[{"title":"b"}]}'
    ->  entries=[{"title":"a"},{"title":"b"}]

Usage: releases__grouped_entries <result> <grouped>
PUB_FUN
releases__grouped_entries() {
  @values __releases__grouped_entries__groups "$2"
  @arr __releases__grouped_entries__none
  @reduce "$1" __releases__with_entries "$__releases__grouped_entries__groups" "$__releases__grouped_entries__none"
}

: <<'FUN'
@reduce callback: assigns to the variable $1 the entries $2 followed by the
entries of the group $3.
FUN
__releases__with_entries() {
  @concat "$1" "$2" "$3"
}

__releases__render_group() {
  __releases__render_group__doc="$2"
  __releases__render_group__group="$3"
  __releases__render_group__grouped="$4"

  @get __releases__render_group__header "$__releases__render_group__group" '.header'
  @get __releases__render_group__entries "$__releases__render_group__grouped" "$__releases__render_group__header"

  if @len __releases__render_group__count "$__releases__render_group__entries"; [ "$__releases__render_group__count" -eq 0 ]; then
    @copy "$1" "$__releases__render_group__doc"
    return
  fi

  __releases__render_group__doc="$(markdown__h2 "$__releases__render_group__doc" "$__releases__render_group__header")"
  @reduce __releases__render_group__doc __releases__render_bullet "$__releases__render_group__entries" "$__releases__render_group__doc"
  @copy "$1" "$(markdown__nl "$__releases__render_group__doc")"
}

__releases__render_bullet() {
  @copy "$1" "$(markdown__bullet "$2" "$(releases__format_bullet "$3")")"
}

:<<'PUB_FUN'
Prints one review as its release-notes bullet: the inline labels, the title,
the review reference spelled the way the forge on the run writes it, and the
author. The author is a mention, unless the review has a byline, which is
then written as it is.

  releases__format_bullet '{"title":"Fix crash","review_number":"42","author":"dev","inline_labels":["godot"]}'
    ->  `godot` Fix crash (!42) @dev      on GitLab
    ->  `godot` Fix crash (#42) @dev      on Forgejo or GitHub
  releases__format_bullet '{"title":"Fix crash","review_number":"42","author":"dev","byline":"by dev","inline_labels":[]}'
    ->  Fix crash (!42) by dev            on GitLab

Usage: releases__format_bullet <entry>
PUB_FUN
releases__format_bullet() {
  __releases__format_bullet__entry="$1"

  @let "$__releases__format_bullet__entry" __releases__format_bullet__ title review_number author inline_labels

  # Each label as inline code: the labels joined by the backticks between
  # two of them, and one backtick at each end.
  # shellcheck disable=SC2016  # the backticks are text, not a command
  @join __releases__format_bullet__prefix "$__releases__format_bullet__inline_labels" '` `'
  __releases__format_bullet__prefix="${__releases__format_bullet__prefix:+\`$__releases__format_bullet__prefix\`}"
  __releases__format_bullet__ref="$(forge__review_ref "$__releases__format_bullet__review_number")"
  @get __releases__format_bullet__byline "$__releases__format_bullet__entry" '.byline' "@${__releases__format_bullet__author}"
  echo "${__releases__format_bullet__prefix:+$__releases__format_bullet__prefix }${__releases__format_bullet__title} (${__releases__format_bullet__ref}) ${__releases__format_bullet__byline}"
  @unlet __releases__format_bullet__ title review_number author inline_labels
}
