#!/bin/sh

:<<'FRAGMENT'
Assigning a GitLab merge request to the people named by their usernames.

GitLab's mutations address a user by a global id, which a caller holding a
username would have to look up first. The /assign quick action takes the
mention instead, so this spells the assignment the way a person types it.
FRAGMENT

:<<'PUB_FUN'
Assigns merge request .review_number of the project the options name to every
username in the struct array $2, and does nothing at all when that array is
empty. The options carry .token, and .owner/.repo where the manifest is not
the project being written to.

Usage: gitlab_assign_review '{"review_number":"12","token":"t"}' '["blizz"]'
PUB_FUN
gitlab_assign_review() {
  if [ "$(@len "$2")" -eq 0 ]; then
    return 0
  fi

  __gitlab_assign_review__mentions="$(@map __gitlab_api__mention_of "$2")"
  __gitlab_assign_review__action="/assign $(@join "$__gitlab_assign_review__mentions" " ")"

  gitlab_create_mr_comment \
    "$(__gitlab_api__normalize_review_options "$1")" \
    "$__gitlab_assign_review__action" \
    > /dev/null
}

:<<'FUN'
One username as the mention GitLab resolves to that user. @map hands each
element over still JSON-encoded, so the name is unwrapped before the mention
is spelled.

Usage: __gitlab_api__mention_of '"blizz"'   # -> @blizz
FUN
__gitlab_api__mention_of() {
  printf '@%s\n' "$(@unwrap "$1")"
}
