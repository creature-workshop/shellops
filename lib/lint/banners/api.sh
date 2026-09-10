#!/bin/sh

import "$SHELLOPS_DIR/lib/git/api.sh"

: <<'DOC'
Enforcement for the banners-mean-split rule: a banner comment marks a section
boundary the language cannot enforce, and the rule wants that boundary made
real -- its own file -- instead of drawn or labelled. Two detectors scan
shell, awk, jq, and bats sources: one rejects comment lines drawn as
dividers, the other rejects free-floating comment runs -- whole-line
comments followed by a blank line or EOF instead of the code they document,
which makes them section labels whatever they are drawn with.

The detectors are awks over the shared lib/lint scanner runtime, so heredoc
bodies (usage text, embedded fixtures) are never policed. The file preamble
-- the comment runs above the first code line -- is exempt from the floating
check, and directive comments (shellcheck, bats tags, waivers) never flag.
DOC

# Absolute paths so the awk programs resolve regardless of the caller's cwd.
# Heredoc tracking comes from the shared lib/lint scanner runtime.
__banner_lint__DIR="$SHELLOPS_DIR/lib/lint/banners"
__banner_lint__RUNTIME="$SHELLOPS_DIR/lib/lint/scan.awk"

: <<'DOC'
Prints every finding the divider and floating detectors report in <file>, as
"<file>:<lineno>: <why>". Each detector is its own awk program (awk rules
cannot be namespaced), so the file is scanned once per detector.
DOC
__banner_lint__scan_file() {
  [ -f "$1" ] || return 0

  awk \
    -v fname="$1" \
    -f "$__banner_lint__RUNTIME" \
    -f "$__banner_lint__DIR/divider_banner.awk" \
    "$1"

  awk \
    -v fname="$1" \
    -f "$__banner_lint__RUNTIME" \
    -f "$__banner_lint__DIR/floating_comment.awk" \
    "$1"
}

: <<'DOC'
  Runs both banner detectors over <files...>, printing every offender it
  finds rather than stopping at the first.

  Usage: __banner_lint__audit <files...>

  Returns 0 when every file is clean, 1 otherwise.
DOC
__banner_lint__audit() {
  __banner_lint__audit__violations=0

  for __banner_lint__audit__file in "$@"; do
    __banner_lint__audit__hits="$(
      __banner_lint__scan_file "$__banner_lint__audit__file"
    )"

    [ -n "$__banner_lint__audit__hits" ] || continue
    log "$__banner_lint__audit__hits"
    __banner_lint__audit__violations=1
  done

  return "$__banner_lint__audit__violations"
}

# Reports <headline> as an error, then each remaining argument as a hint line.
__banner_lint__reject() {
  error "$1"
  shift

  for __banner_lint__reject__hint in "$@"; do
    hint "$__banner_lint__reject__hint"
  done
}

: <<'DOC'
  Rejects banner comments of either kind. A divider banner is a run of five
  or more identical divider characters after the character that opens the
  comment. A floating banner is a run of whole-line comments followed by a
  blank line or EOF instead of code -- a section label rather than a doc
  attached to the thing below. Either way a banner names a concern the file
  wants to shed; split that concern into its own file.

  Exempt from the floating check: the file preamble (the comment runs above
  the first code line), directive comments, and inline trailing comments.

  Usage: banner_lint_no_banner_comment <opts> <files...>

  <opts> is the run's options object; this check reads nothing from it.

  Waiver: a banner that is load-bearing data is kept with a
    `# banner-lint: allow` comment on, or within three lines above, the
    offending line (explaining why, per house style).

  Returns 0 if no file carries one, 1 otherwise (offenders printed to
  stderr).
DOC
banner_lint_no_banner_comment() {
  shift
  __banner_lint__audit "$@" && return 0

  __banner_lint__reject "Banner comments draw a boundary the language cannot enforce." \
    "Split the concern the banner names into its own file (banners-mean-split);" \
    "a comment must document the code directly beneath it, or fold what it" \
    "says into the file's doc comment. If the line is load-bearing data," \
    "mark it with '# banner-lint: allow' and explain why."
  return 1
}
