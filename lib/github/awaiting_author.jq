# One pull request as a record of who is waiting on its author, or nothing.
#
# Input: {pull: <a pull request>, reviews: [<its reviews, oldest first>]}
# Output: {iid, url, branch, draft, reviewers: [login...]}, or empty when no
#         reviewer is waiting.
#
# GitHub keeps every review a user ever left, so a user's word is their latest
# review; it counts only while it says CHANGES_REQUESTED and the user is not
# back among requested_reviewers, which is where a re-request puts them. A
# pull request nobody is waiting on drops out entirely: the question is who is
# waiting, and an empty reviewer list would answer it with a lie.

def latest_by_user:
  group_by(.user.login) | map(sort_by(.submitted_at) | last);

def asked_again:
  [.pull.requested_reviewers[]?.login];

def still_waiting($again):
  select(.state == "CHANGES_REQUESTED" and (.user.login as $login | $again | index($login) | not));

def waiting:
  asked_again as $again
  | .reviews | latest_by_user | map(still_waiting($again) | .user.login);

def record:
  {iid: .pull.number, url: .pull.html_url, branch: .pull.head.ref, draft: .pull.draft, reviewers: waiting};

def somebody_waiting:
  select((.reviewers | length) > 0);

record | somebody_waiting
