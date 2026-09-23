# lib/github/tags.sh (fragment)

Tags on a GitHub repository: whether one exists, the wait for a mirrored one to
arrive, and the v* and release tags it carries.

## Public functions

### `github__tag_exists`

Checks whether a tag ref exists on a GitHub repository.
Returns 0 if the tag exists, 1 otherwise.

Usage: github__tag_exists "$repo_options"

### `github__list_tags`

Lists all v* tags on a GitHub repository.

Usage: github__list_tags "$repo_options"

### `github__list_release_tags`

Lists all release tag names on a GitHub repository.

Usage: github__list_release_tags "$repo_options"

### `github__tag_carried`

Prints true when the repository holds the tag .tag names and false when it
does not, which is an answer and not a failure: a mirrored tag arrives on the
mirror's own clock. A refusal that is not absence, a bad token say, fails
with the request's own message.

Usage: github__tag_carried "$repo_options"

### `github__wait_for_tag`

Waits until the repository holds the tag .tag names, looking every .interval
seconds for at most .timeout seconds, the ceiling a push mirror's update
window sets. Fails once the wait runs out, or when the repository cannot be
asked; it never creates the tag itself, since a tag GitHub does not carry is
one the mirror has not sent.

Usage: github__wait_for_tag "$repo_options"

## Private functions


