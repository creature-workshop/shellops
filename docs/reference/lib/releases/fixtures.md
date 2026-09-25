# lib/releases/fixtures.sh (fragment)

The on-disk release shapes a test needs standing up before it can assert
anything.

A fixture is domain knowledge -- what a repository looks like once it has
released, and what has to be there alongside it for a case to mean something
-- so it belongs to the module that owns the domain rather than to whichever
suite needed it first. It sits beside api.sh instead of inside it so importing
the releases module does not hand production code a set of fixtures.

Nothing here knows what runs it: paths are given, not read out of a harness
variable.

## Public functions

### `releases__fixture_attempt_repo`

Builds a repository at <dir> shaped like the end of a certification attempt
(ADR 000044), and prints <dir>.

The trunk, main, carries a landing tagged <dev-tag>. Every <record-tag> that
follows sits on a record off the trunk: a commit whose parent is that landing,
whose tree differs from it in manifest.json alone, and whose message carries
the Release-Record trailer, so no branch reaches it and only its tag does.
The trunk then moves one landing past, untagged, which is where the release
job stands when it reads the tags. Every commit is dated one minute after
the last, so the tags' dates order the way the commits were made.

The names are taken as written, so a case about tag prefixes gives the tags
the form it means to test.

Usage: releases__fixture_attempt_repo "$BATS_TEST_TMPDIR/repo" 1.2.0-dev.9 1.2.0-alpha.1 1.2.0-rc.1 1.2.0

## Private functions

- `__releases__fixture__init`
- `__releases__fixture__landing`
- `__releases__fixture__record`
- `__releases__fixture__record_message`
- `__releases__fixture__commit`
- `__releases__fixture__tag`

