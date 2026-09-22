# lib/linear/links.sh (module)

Showing Linear references to a reader: the panel a bot posts listing them, and
the URL each identifier links to.

Separate from lib/linear/refs.sh because that module reads references out of
prose and this one writes them back into it. Separate from the actions that post
the panel because what a reference looks like is not a policy about when to say
it.

## Public functions

### `linear__reference_panel`

Prints a markdown list of every mentioned identifier as a link, titled by the
issue behind it where one resolved.

MENTIONS is the identifiers to list; ISSUES is whatever was fetched for them,
which may be fewer. An identifier no fetch answered for still links, built from
ISSUES' own URLs, so the list reads the same whether or not one lookup happened
to fail -- and only a run that resolved nothing at all leaves identifiers bare.

Usage: linear__reference_panel "$mentions" "$issues"

### `linear__issues_url_prefix`

Prints the URL prefix identifiers link under, taken from the first of ISSUES
carrying a URL. Nothing when none of them do.

Usage: linear__issues_url_prefix "$issues"

### `linear__issue_link`

Prints IDENTIFIER as a markdown link followed by ISSUE's title, or as a bare
identifier when neither ISSUE nor PREFIX gives it a URL.

Usage: linear__issue_link "OPS-51" "$issue" "https://linear.app/team/issue"

## Private functions

- `__linear__links__append_issue_line`
- `__linear__links__issue_url`
- `__linear__links__issue_by_identifier`

