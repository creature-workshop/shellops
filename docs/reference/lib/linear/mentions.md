# lib/linear/mentions.sh (module)

Which Linear issues a code review names, and what Linear knows about them.

A mention is a mention: every identifier in the title, the description, the
head branch name, or a comment as its author wrote it counts, and nothing here
weighs whether it deserves to. The one comment left out is the prompt
linear/sync-refs maintains, which is a projection of this set and would pin an
identifier the author had since removed.

## Public functions

### `linear__prompt_marker`

Prints the marker the Linear prompt comment opens with.

Usage: linear__prompt_marker

### `linear__review_head_branch`

Prints the branch the code review is merging, as the runner names it, and
nothing outside a code-review pipeline.

Usage: linear__review_head_branch

### `linear__review_mentions`

Prints the issue IDs the code review names, as a canonical struct array, and
an empty array when TEAM_KEY is empty: without a team no text can name an
issue.

  linear__review_mentions "$review" "$comments" "OPS"  ->  ["OPS-10","OPS-51"]

Usage: linear__review_mentions "$review" "$comments" "$team_key"

### `linear__resolve_mentions`

Prints the issues Linear knows about among the mentioned identifiers, and an
empty array when nothing can be asked: no LINEAR_API_KEY, no team, or no
mentions. An identifier Linear will not answer for is left out.

Usage: linear__resolve_mentions "$mentioned" "$team_key"

### `linear__key_options`

Prints Linear options carrying the key from the environment.

Usage: linear__key_options

## Private functions

- `__linear__mentions__sources`
- `__linear__mentions__comment_bodies`
- `__linear__mentions__add_authored_body`

