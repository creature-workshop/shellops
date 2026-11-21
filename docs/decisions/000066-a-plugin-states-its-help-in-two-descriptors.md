# ADR.66: A plugin states its help in two descriptors of fixed text, a short line and optional details, and has no doc block

- Status: approved
- Date: 2026-11-21
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/722
- Implementation: OPS-1854

## Context

A reader asks a plugin for two texts: one line for a table that lists
several plugins, and the prose that describes what the plugin does. Today
a plugin writes them in two places:

```sh
:<<'DOC'
What earns shellops the alpha certification: the internal copies, origin and its mirror, ran the candidate's
pipeline green, as _pipelines_certification.sh asks them. See
lib/certification/api.sh for what the methods mean.
DOC
@certification.alpha() {
  @summary() {
    println "alpha: the internal copies, origin and its mirror, ran the candidate's pipeline green."
  }
  ...
}
```

Nothing checks that the two agree. All 87 plugins have a doc block, and
32 of them have no `@summary`.

Three decisions limit the answer:

- [ADR.39@shellops](000039-help-and-the-reference-are-two-renderings-of-one-tree.md)
  makes the compile the only extractor of documentation, and the compile
  reads a file without running it.
- [ADR.14@shellops](000014-role-signatures-declared-on-the-kind.md)
  generates the usage line and the arguments from the signature that the
  kind declares.
- ADR.64 (shellops!715) gives a kind and each of its methods two
  descriptors, `@help.short` and `@help.details`, stated in the body.

## Decision

A plugin states the same two descriptors in its body. It has no doc block
and no `@summary`:

```sh
@certification.alpha() {
  @help.short "The internal copies ran the candidate's pipeline green."
  @help.details \
    "The internal copies are origin and its mirror." \
    "_pipelines_certification.sh asks each copy for the result of the" \
    "candidate's pipeline."

  @certify() {
    ...
  }
}
```

- A descriptor describes the plugin. It is not a method, and nothing
  calls it. A value or a constant that a plugin has is still a method.
- Every plugin states `@help.short`, with one literal string: one line
  that says what the plugin does.
- A plugin may state `@help.details`: the prose that nothing else states.
  It takes literal strings, one for each line, or `--file <path>`, which
  names a text file beside the plugin.
- The compile reads both texts when it lowers the plugin, without running
  it. The compile fails, and names the plugin, when `@help.short` is
  missing or an argument is not a literal string. It also fails when a
  plugin has a doc block or a `@summary`.
- Neither text contains a usage line, arguments, flags or what a method
  returns. The renderer generates those from the kind's signature for
  each method (ADR.14).
- Both texts go on the plugin's node in the lowered tree (ADR.39). A
  table shows the short text only. Help and the reference show the short
  text, the generated usage, the details and the generated arguments, in
  that order.

## Consequences

- Every plugin has a line for a table, and the details do not repeat it.
- The 87 plugins need a sweep. The 55 `@summary` methods become
  `@help.short`, and 32 plugins get one. Each doc block becomes the
  plugin's `@help.details`, without the sentences that repeat the short
  text or describe the kind's methods. A plugin with nothing left to say
  has no details.
- The eleven `<kind>__summary` functions print the short text from the
  plugin's node, and call no method.
- The interpreter runs a plugin's body to load it, so it defines the two
  descriptors as commands until the compile lowers every kind (OPS-1502).
- The sweep comes with a lint check, which the compile takes over for
  each kind whose plugins it lowers.
