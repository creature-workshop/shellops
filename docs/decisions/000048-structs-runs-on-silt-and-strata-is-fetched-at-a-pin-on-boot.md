# ADR.48: structs runs on SILT in three tiers, and strata is fetched at a pin on boot and never tracked

- Status: approved
- Date: 2026-09-27
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/@@MR@@
- Argued from: https://app.notion.com/p/3e764bb41da6811cb429f6e67320f7fd
- Implementation: OPS-1399, the project "shellops: structs runs on SILT, and jq leaves"

## Context

Every structs verb starts a jq today, and most do what a shell can: one
`ops lint` starts 1,499, of which 666 unquote a string and 417 read a value
whole or ask its type.

strata holds the answer as a library,
[ADR.32@strata](https://gitlab.creature-workshop.com/ksoft/strata/-/blob/main/adrs/000032-silt/adr.md):
SILT, one node per line with its type on the line, read and written in
POSIX shell and in awk. strata already carries shellops as a submodule to
check itself
([ADR.33@strata](https://gitlab.creature-workshop.com/ksoft/strata/-/blob/main/adrs/000033-dependencies/adr.md)),
so a submodule the other way makes a recursive checkout walk both
histories, and a copy kept in shellops is a second source to keep in step.

```
measured 2026-09-27 on nataal, against gitlab.creature-workshop.com
git fetch --depth 1 <strata> <commit>         0.65 s   1.8 MB
git fetch --depth 1 <shell-logs> <commit>     0.37 s   0.3 MB
SILT loaded from the fetched tree             sh, dash and bash
```

## Decision

- A structs value in flight is SILT. It is JSON only where it leaves the
  process, a file, a request body, a forge, through strata's translators.
- A verb runs in one of three tiers under one contract: POSIX shell under
  strata's threshold, awk over stdin above it, the strata binary where one
  is present. The document's size picks the tier per call;
  `STRUCTS_BACKEND` picks awk or the binary once per process.
- A value MUST NOT cross a process boundary as an argument or an
  environment string. A process reads its document on stdin and a second
  one from a file.
- A verb answers in a variable the caller names. `x=$(@verb ...)` stays,
  as sugar over it.
- shellops names the strata commit it runs on in one plain file,
  `lib/structs/strata.pin`, read with no structs verb.
- The first step of boot
  ([ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md))
  fetches that commit, and the shell-logs commit it pins, by git into
  `.ops/cache/strata/<commit>/`. It is POSIX sh and calls no structs verb,
  since install itself runs on structs.
- `.envrc` sets `SILT_DIR` to the fetched tree. A tree present at the
  pinned commit is not fetched again.
- Nothing of strata is tracked, in shellops or in a consumer. strata MUST
  NOT be a submodule of shellops, nor copied into it.
- The pin moves in a merge request of its own.

## Consequences

- A first boot needs the forge twice, once for shellops and once for
  strata. With no tree and no network, boot fails naming the commit.
- The fetched tree rides the CI job cache under `.ops/cache/`, so a job
  pays the fetch on a miss alone.
- The binary, when strata releases one, arrives by the same path.
- The cycle is held open by the pins: the shellops that checks strata runs
  on an earlier strata.
- `@jq` stays until its callers are swept, at one translation a call, and
  the awk JSON backend retires with jq.
- The differential suite is what holds the tiers to one answer, so it
  gates.
