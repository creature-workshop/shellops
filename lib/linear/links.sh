#!/bin/sh
# shellcheck disable=SC2119  # bare @arr is the structs empty constructor

:<<'MODULE'
Showing Linear references to a reader: the panel a bot posts listing them, and
the URL each identifier links to.

Separate from lib/linear/refs.sh because that module reads references out of
prose and this one writes them back into it. Separate from the actions that post
the panel because what a reference looks like is not a policy about when to say
it.
MODULE

import \
  "$SHELLOPS_DIR/lib/structs/api.sh" \
  "$SHELLOPS_DIR/lib/markdown/api.sh" \
  "$SHELLOPS_DIR/lib/linear/refs.sh"

:<<'PUB_FUN'
Prints a markdown list of every mentioned identifier as a link, titled by the
issue behind it where one resolved.

MENTIONS is the identifiers to list; ISSUES is whatever was fetched for them,
which may be fewer. An identifier no fetch answered for still links, built from
ISSUES' own URLs, so the list reads the same whether or not one lookup happened
to fail -- and only a run that resolved nothing at all leaves identifiers bare.

Usage: linear__reference_panel "$mentions" "$issues"
PUB_FUN
linear__reference_panel() {
  __linear__reference_panel__lines="$(@arr "**Linear issues referenced**" "")"
  __linear__reference_panel__prefix="$(linear__issues_url_prefix "$2")"
  __linear__reference_panel__listed="$(
    @reduce __linear__links__append_issue_line \
      "$1" \
      "$__linear__reference_panel__lines" \
      "$2" \
      "$__linear__reference_panel__prefix"
  )"

  markdown__render "$__linear__reference_panel__listed"
}

__linear__links__append_issue_line() {
  __linear__links__append_issue_line__ref="$(@unwrap "$2")"
  __linear__links__append_issue_line__issue="$(
    __linear__links__issue_by_identifier "$3" "$__linear__links__append_issue_line__ref"
  )"
  __linear__links__append_issue_line__item="$(
    linear__issue_link \
      "$__linear__links__append_issue_line__ref" \
      "$__linear__links__append_issue_line__issue" \
      "$4"
  )"

  @push "$1" "- $__linear__links__append_issue_line__item"
}

:<<'PUB_FUN'
Prints the URL prefix identifiers link under, taken from the first of ISSUES
carrying a URL. Nothing when none of them do.

Usage: linear__issues_url_prefix "$issues"
PUB_FUN
linear__issues_url_prefix() {
  __linear__issues_url_prefix__issue="$(@first "$1")"
  __linear__issues_url_prefix__url="$(@get "$__linear__issues_url_prefix__issue" '.url')"
  @defined "$__linear__issues_url_prefix__url" || return 0

  linear__issue_url_prefix "$__linear__issues_url_prefix__url"
}

:<<'PUB_FUN'
Prints IDENTIFIER as a markdown link followed by ISSUE's title, or as a bare
identifier when neither ISSUE nor PREFIX gives it a URL.

Usage: linear__issue_link "OPS-51" "$issue" "https://linear.app/team/issue"
PUB_FUN
linear__issue_link() {
  __linear__issue_link__url="$(__linear__links__issue_url "$1" "$2" "$3")"
  if ! @defined "$__linear__issue_link__url"; then
    printf '%s\n' "$1"
    return 0
  fi

  __linear__issue_link__link="$(markdown__link "$__linear__issue_link__url" "$1")"
  __linear__issue_link__title="$(@get "$2" '.title')"
  if ! @defined "$__linear__issue_link__title"; then
    printf '%s\n' "$__linear__issue_link__link"
    return 0
  fi

  printf '%s — %s\n' "$__linear__issue_link__link" "$__linear__issue_link__title"
}

:<<'FUN'
Prints the URL an identifier links to: the resolved issue's own, or
PREFIX/IDENTIFIER when nothing resolved it. Nothing at all when there is no
prefix either, which is what leaves an identifier bare.
FUN
__linear__links__issue_url() {
  __linear__links__issue_url__url="$(@get "$2" '.url')"
  if @defined "$__linear__links__issue_url__url"; then
    printf '%s\n' "$__linear__links__issue_url__url"
    return 0
  fi

  @defined "$3" || return 0
  printf '%s/%s\n' "${3%/}" "$1"
}

: <<'FUN'
The issue among ISSUES that IDENTIFIER names, or nothing.
FUN
__linear__links__issue_by_identifier() {
  __linear__links__issue_by_identifier__matching="$(
    @filter "$1" ".identifier == \"$2\""
  )"
  if [ "$(@len "$__linear__links__issue_by_identifier__matching")" -eq 0 ]; then
    return 0
  fi

  @first "$__linear__links__issue_by_identifier__matching"
}
