# lib/gitlab/assignees.sh (fragment)

Assigning a GitLab merge request to the people named by their usernames.

GitLab's mutations address a user by a global id, which a caller holding a
username would have to look up first. The /assign quick action takes the
mention instead, so this spells the assignment the way a person types it.

## Public functions

### `gitlab_assign_review`

Assigns merge request .review_number of the project the options name to every
username in the struct array $2, and does nothing at all when that array is
empty. The options carry .token, and .owner/.repo where the manifest is not
the project being written to.

Usage: gitlab_assign_review '{"review_number":"12","token":"t"}' '["blizz"]'

## Private functions

`__gitlab_api__mention_of`

