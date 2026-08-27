#!/bin/sh

:<<'DOC'
Prints the CLI words that merge a review branch on GitLab, as this adaptor's
member of the review-merge-command contract.

Usage: gitlab_review_merge_command   # -> glab mr merge
DOC
gitlab_review_merge_command() {
  printf 'glab mr merge\n'
}
