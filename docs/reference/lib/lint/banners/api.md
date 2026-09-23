# lib/lint/banners/api.sh (module)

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

## Public functions

### `lint__banners__banner_lint_no_banner_comment`

  Rejects banner comments of either kind. A divider banner is a run of five
  or more identical divider characters after the character that opens the
  comment. A floating banner is a run of whole-line comments followed by a
  blank line or EOF instead of code -- a section label rather than a doc
  attached to the thing below. Either way a banner names a concern the file
  wants to shed; split that concern into its own file.

  Exempt from the floating check: the file preamble (the comment runs above
  the first code line), directive comments, and inline trailing comments.

  Usage: lint__banners__banner_lint_no_banner_comment <opts> <files...>

  <opts> is the run's options object; this check reads nothing from it.

  Waiver: a banner that is load-bearing data is kept with a
    `# banner-lint: allow` comment on, or within three lines above, the
    offending line (explaining why, per house style).

  Returns 0 if no file carries one, 1 otherwise (offenders printed to
  stderr).

## Private functions

- `__lint__banners__scan_files`
- `__lint__banners__audit`

## Constants and variables

### `__lint__banners__DIR` (private constant)

The directory of the awk programs, absolute so the caller's cwd does not matter.

### `__lint__banners__RUNTIME` (private constant)

The scanner runtime every program is loaded with; it tracks the heredocs.

