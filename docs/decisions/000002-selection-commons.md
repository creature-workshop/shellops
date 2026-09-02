# 000002 — The selection commons

Status: accepted · 2026-09-02

## Context

ADR 000001 makes `native` the target default: each runner asks its
framework for its test set. The framework conversation is necessarily
per-runner — vitest executes a list command, cargo walks manifests — but
the other half of selection is identical across runners: keying files to
areas, glob and exclude semantics, pathname arithmetic, resolving which
binary to run. Left unnamed, each new runner re-spells these, and two
spellings of "does this area cover that file" can disagree — reintroducing,
one layer down, exactly the drift `native` exists to kill.

## Decision

The shared half has a name: the **selection commons** — the resolver-owned
primitives under `lib/testing` that any strategy imports rather than
reimplements.

    testing_files_by_area      keying: which areas cover these files
    testing_glob_files         glob/exclude matching over tracked files
    testing_resolve_binary     binary resolution: candidates, then PATH
    lib/testing/jq/path.jq     pathname arithmetic (basename, stem, covers)

The boundary rule: a runner implements only the framework conversation —
enumerating or executing tests. Any selection mechanic that does not need
the framework belongs in the commons. A second spelling of a commons
concern inside a runner is a defect, not a style choice.

## Consequences

- A new native implementation is essentially one function — its framework's
  lister; the commons supplies the rest.
- The shared semantics are tested once, on the commons primitive; runner
  tests cover only the framework conversation.
- When a runner needs a mechanic the commons lacks, it is added to the
  commons first and then used — never grown inside the runner to be
  extracted later.
