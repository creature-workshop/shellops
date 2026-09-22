# lib/gitlab/comments.sh (fragment)

Comments on a GitLab merge request outside the forge contract.

## Public functions

### `gitlab__create_mr_comment`

Creates a note on a GitLab merge request. Same workflow as the issue
variant but resolves the MR GID instead.

Usage: gitlab__create_mr_comment "$options" "$body"

  options must include .review_number (MR iid) and .token.

## Private functions


