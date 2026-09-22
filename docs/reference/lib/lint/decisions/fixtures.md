# lib/lint/decisions/fixtures.sh (fragment)

The on-disk shapes a test of the decision-record checks needs: a repository
whose docs/decisions holds records, a default branch that has moved on with a
record of its own, and a one-page record in a directory of its own. Paths are
given, never read from a harness variable.

The one-page samples sit beside this file: one_page.fixture.md keeps the form,
misshapen.fixture.md breaks its shape, loose_citations.fixture.md cites
without linking, unapproved.fixture.md still says proposed, and
superseded.fixture.md names the record that superseded it.

## Public functions

### `lint__decisions__fixture_repo`

Builds a repository at <dir> whose one commit holds a decision record for each
name that follows, with origin's default branch at that commit. Prints <dir>.

Usage: lint__decisions__fixture_repo "$BATS_TEST_TMPDIR/repo" 000001-a-first.md

### `lint__decisions__fixture_record`

Writes the decision record <name> into the working tree of the repository at
<dir>, uncommitted, the way a branch drafts one. Prints the record's path.

Usage: lint__decisions__fixture_record <dir> <name>

### `lint__decisions__fixture_upstream_record`

Adds the decision record <name> to origin's default branch of the repository
at <dir> in a commit HEAD does not have, the way another merge lands while a
branch is open. The working tree is left as it was.

Usage: lint__decisions__fixture_upstream_record <dir> <name>

### `lint__decisions__fixture_one_page`

Writes the sample <sample> into the working tree of the repository at <dir> as
the one-page record <folder>/<name>/adr.md, uncommitted. Prints the record's
path.

  lint__decisions__fixture_one_page "$repo" adrs 000007-fragments one_page
    ->  $repo/adrs/000007-fragments/adr.md

Usage: lint__decisions__fixture_one_page <dir> <folder> <name> <sample>

## Private functions


