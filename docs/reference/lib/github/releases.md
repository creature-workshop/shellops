# lib/github/releases.sh (fragment)

Releases on a GitHub repository: the one a tag carries.

## Public functions

### `github__release_for_tag`

Prints the release the repository holds for the tag .tag names, as GitHub
describes it, and nothing when the tag has no release, which is an answer
and not a failure. A refusal that is not absence, a bad token say, fails
with the request's own message.

Usage: github__release_for_tag "$repo_options"

## Private functions


