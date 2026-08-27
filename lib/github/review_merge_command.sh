#!/bin/sh

:<<'DOC'
Prints the CLI words that merge a review branch on GitHub, as this adaptor's
member of the review-merge-command contract.

Usage: github_review_merge_command   # -> gh pr merge
DOC
github_review_merge_command() {
  printf 'gh pr merge\n'
}
