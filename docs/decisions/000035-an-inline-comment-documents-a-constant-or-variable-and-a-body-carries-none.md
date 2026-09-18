# 000035 — An inline comment documents a constant or variable, and a function body carries none

2026-09-18

## Context

ADR 000034 builds the tree from heredoc labels, and the comments lint
already retires the `#` block above a function (OPS-299) and the banner
that marks where a file wants to split. Two places are still unruled: the
single `#` line above a constant, which is the natural size for a
one-line fact, and the comment inside a function body.

The documentation-style rule keeps a comment only for what a name cannot
carry, a constraint or a why. Inside a body that why is read by nobody the
reference or `--help` reaches, and the shortest fix to a body that needs
explaining is a comment, where a smaller function belongs.

## Decision

A `#` comment addressed to a reader is allowed in one place: above a
module-root constant or variable, as the one-line form of its heredoc. It
leads with the same label the heredoc would carry, then a colon:

    # CONST: the prose-line cap for a function's doc block
    __comment_lint__FUNC_DOC_CAP=12

The four forms are `CONST`, `PUB_CONST`, `VAR` and `PUB_VAR`. The lowering
fills the same `doc` leaf from either form, and the name check holds the
label to the name as it does for the heredoc. The form is strictly one
line: text that needs a second line is the heredoc, opened on the same
label, and a typed comment that runs on is a finding.

A function body carries no comment addressed to a reader. What a body
would explain goes in the function's doc block, or the body splits until
nothing in it needs explaining.

A line addressed to a tool stays wherever the tool reads it: the shebang,
a shellcheck directive, `# shim: <reason>`, `# doc-comment-check: allow`.
The check knows the registered directives and treats every other `#` line
as addressed to a reader. It carries the escape hatch every check under
`lib/lint` does: its own `# <check>: allow` marker, on the line or within
three lines above it, exempts that one comment, so a case this decision
did not foresee is written down where it sits rather than worked around.

## Consequences

- The check ships with this decision (ADR 000032), under `added_only`
  until its sweep lands; the sweep is one merge request in the OPS-867
  stack (OPS-1048).
- The doc-block classifier under `lib/lint/comments/` and the lowering
  recognise the inline form by one shared rule, as ADR 000034 requires of
  every heading.
- A one-line `#` above a function is a finding, as a multi-line block
  already is: a function's doc is a heredoc, whatever its length.
- This rules shell sources. awk and jq programs, which are files of their
  own with `#` headers, keep their conventions until ruled.
