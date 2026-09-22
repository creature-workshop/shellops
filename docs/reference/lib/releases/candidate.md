# lib/releases/candidate.sh (module)

A rung is earned before its tag is minted (ADR 000025). Before a promotion
tags a merge, the merge is staged at every deployment site the rung
reaches, each site proves it its own way, and every verdict must be green.

What staging and proving mean is the site's kind's to say
(lib/sites/api.sh): a forges site pushes the merge to each of its forges'
candidate branch and waits for each forge's run of it. A site that names no
kind proves nothing. A stable version is never a candidate: the rc below it
stands for it, under the review that gates stable (ADR 000025).

## Public functions

### `releases__release_candidate`

Proves <sha> as the candidate for <version>. The commit is staged at every
deployment site the version's rung reaches; then each site's verdicts are
waited for. When there is nothing to prove, no version planned, a stable
version, or a rung that reaches no site that proves a candidate, it says so
and succeeds. Non-zero when the ladder does not climb the rung, a site cannot
be staged, or any verdict is not green, naming each that was not.

Usage: releases__release_candidate <sha> <version>

## Private functions

- `__releases__candidate__sites_to_prove`
- `__releases__candidate__collect_site`
- `__releases__candidate__stage_all`
- `__releases__candidate__stage_refused`
- `__releases__candidate__verdicts`
- `__releases__candidate__collect_verdicts`
- `__releases__candidate__at_site`
- `__releases__candidate__verdict`
- `__releases__candidate__describe`
- `__releases__candidate__describe_one`

## Constants and variables

### `__releases__candidate__STABLE` (private constant)

The rung a clean version sits on, the versions library's word for it.

### `__releases__candidate__UNANSWERED` (private constant)

The verdict recorded for a site that could not be asked at all.

