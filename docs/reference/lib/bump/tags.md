# lib/bump/tags.sh (fragment)

What the git tags leave free: whether a version is already tagged, the first
slot at a bump level that no tag holds, and the next dev increment available
for a target release.

Its own module because this is the one place the planners leave the version
struct and ask the repository a question. A tag counts in either form, bare or
v-prefixed, since a repository may carry either or be mid-move, and a repo with
no tags at all answers every question with "free".

## Private functions

- `__bump__tag_exists`
- `__bump__ensure_tag_available`
- `__bump__next_dev_inc`
- `__bump__next_dev_inc_for`

