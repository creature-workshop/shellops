# ADR.43: Medium is not destination: a destination declares the flavour of its body and the media it carries

- Status: approved
- Date: 2026-09-21
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/530
- Implementation: OPS-1218

## Context

`action profile report` prints its table to the terminal and keeps a
managed comment on the review, and the two are one function with a flag
between them. The churn report (OPS-1198) is read on a terminal now and is
posted on the Monday routine's ticket next; the forks report belongs on a
review as a comment and could belong in a README as a file. Where a report
goes and what it is written in are named in one breath, and a
`--format glfm --publish gitlab-comment` says the same fact twice, one of
which can be wrong.

## Decision

Medium and destination are two things. The markdown flavours, csv, tty, png
and pdf are media, each a render plugin ([ADR.42@shellops](000042-rendering-is-a-kind-per-medium-and-a-markdown-plugin-is-one-flavour.md)). A README in the
checkout, a managed comment on a merge request and a comment on a Linear
ticket are destinations, places a rendering goes.

A destination has a body and may carry attachments, and it declares both:
the one flavour its body takes, and the media it can carry beside the body.
A Linear comment's body is Linear's markdown and it carries files; a
merge-request comment's body is GLFM and it carries uploads; a README's body
is the forge intersection and it carries images beside it in the tree. So a
caller names where, never what: the runner renders the body in the
destination's flavour, renders each attachment the caller asks for in its
medium, and refuses one the destination cannot carry.

A destination is a plugin of a later kind, `@destination.<name>`:

```
gitlab-comment    body glfm; carries png and csv as uploads; a managed
                  comment on the review, keyed on a marker
linear-comment    body linear; carries png and csv as attachments; a
                  comment on a ticket found by id
readme            body the forge intersection flavour; carries png beside
                  it in the tree
```

The report runner's `--publish <destination>` resolves the body's flavour
through the destination, and a destination naming a flavour or medium with
no plugin fails at load naming both. Until the kind exists, the runner's
`--format` takes a flavour id and prints to stdout, and nothing publishes.

## Consequences

- OPS-1218 builds the kind. The managed comment `action profile report`
  keeps is its first destination, and `action report forks --publish
  gitlab-comment` keeps that same comment.
- Publish, the network step of
  [ADR.10@global](https://gitlab.creature-workshop.com/ksoft/global-adrs/-/blob/main/adrs/000010-checks-report-failures/adr.md),
  is a destination's method and never a report's or a renderer's, so a report
  and a flavour are tested without a token, and a destination's test is the
  one that reaches a host.
- Adding a place to post is one destination plugin naming flavours and media
  that exist; adding a flavour or a medium is one render plugin; neither
  touches a report.
- A body takes one flavour because one text is parsed by one renderer. What
  a destination carries beside it is a list, and the list is the
  destination's to declare.
