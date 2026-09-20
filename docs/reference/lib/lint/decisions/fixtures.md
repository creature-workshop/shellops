# lib/lint/decisions/fixtures.sh (fragment)

The on-disk shapes a test of the decision-record checks needs: a repository
whose docs/decisions holds records, and a default branch that has moved on
with a record of its own. Paths are given, never read from a harness variable.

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

## Private functions


