# 000038 — The compiled tree ships as one file, .ops/@, and a module the engine has not compiled is imported from its source

2026-09-18

- Status: superseded by [ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md)

## Context

ADR 000010 tracks compiled output so a consumer pipeline compiles nothing,
ADR 000013 keeps that tree complete with a one-line shim for every module
the engine has not compiled, and ADR 000037 puts it under
`.ops/__unp@cked__/`. When the type kind landed, the tree held 248 tracked
files: four lowered type plugins and 244 shims, one per library module,
each saying only that its module is imported from its own file. A module
added under `lib/` needs its shim committed, so a rebase onto a main that
added modules ends in a "compile: shims" commit, and a review of a plugin
change carries a tree of files nobody reads. Generated output is tracked to
be run, not read; nobody reviews the JavaScript a TypeScript build emits.

Two facts hold the design. The importer already decides per path what to
source, so a rule it can apply itself needs no file standing in for it. And
the checkout that runs a bundle also holds the program that packs and
unpacks it, so the two ship at one commit and no archive format has to be
read by anything.

## Decision

`ops compile` writes one tracked file per owner, `<owner>/.ops/@`: the
bundle, a POSIX shell program that, run through its unpacker in the
directory the compiled tree belongs at, writes every compiled file back.
The bundle is the tree and nothing else: each file in LC_ALL=C path order,
as the directory it needs and a call that writes its text from a quoted
heredoc. The writer is the unpacker's, `lib/self/bundle`, defined in the
shell that runs the bundle from the shell's builtins alone. No mode, owner
or time is recorded, so one tree packs to the same bytes on every machine.
The bundle carries no header: it and its unpacker ship at one commit, and a
consumer's bundle is written and unpacked by the shellops its submodule
pins, so nothing has to read a version to know the format. The program is
compressed, so a diff of the bundle reads as changed bytes, by an LZW of
shellops's own written in awk: twelve-bit codes, each two characters of a
sixty-four-character alphabet, the table starting over past its size. No
compressor the spec names ships on a runner and gzip is not POSIX, while
awk is, so the packer and unpacker are two small programs beside the
module and a bundle's bytes are a function of its tree alone, the same
under every awk on every machine. `ops compile` still rewrites the bundle
only when what it carries changes, so an unchanged tree leaves the file's
bytes and time alone, and CI's check compares unpacked trees.

`.ops/__unp@cked__/`, named for where its files came from, is what the
bundle unpacks to: derived, ignored, and laid down by the first shell to
find it missing or older than the bundle.
That shell is `.envrc`, before the structs library reads its scalars out of
the tree, so a fresh checkout loads on its first shell and every entrypoint,
`ops install` included, goes through it. Every later shell asks the disk
one question per owner and forks nothing. A tree is put in place by two
renames, so no shell meets a half-written one, and two shells unpacking at
once each end with the same whole tree.

The bundle holds engine output alone. `import` sources a library module's
compiled copy when the tree holds one and the module's own file otherwise,
one builtin test per import. The shim retires: it was that rule written to
disk, and the three risks ADR 000013 names for the rule (a stale compiled
copy, a source edit not seen, a module that moved) fell on a shim exactly
as they fall on the rule, the drift check answering the first for both.
With the shim go its marker, `# shim: <reason>`, and the strictness setting
of ADR 000016. What an experiment is, and how a consumer reaches one, is a
question for the engine that can tell an experiment from a module it has
not reached (OPS-621, OPS-1033).

`ops compile --unpacked` writes the tree and leaves the bundle as it is, so
a compile can be read before it is packed; `SHELLOPS_COMPILE_UNPACKED` does
the same for a shell, and the pre-commit hook clears it, so a commit always
carries the bundle. CI's drift check lowers every plugin afresh, unpacks the
committed bundle beside it, and fails naming each path the two disagree
on, or the bundle itself when it is missing.

The name `@` gives that character a third meaning beside the structs API
and the op adaptors (ADR 000031): the one file under `.ops/` that is
generated and tracked, short enough to be remembered.

## Consequences

- `.ops/@` is tracked, marked generated so review collapses it, and binary
  so a conflict on it is settled by running the compile.
  `.ops/__unp@cked__/` is ignored, in shellops and in a consumer that
  compiles a type plugin of its own.
- A deleted or stale bundle cannot land, and a checkout without one says
  so: the pre-commit hook rewrites and stages the bundle on every commit,
  CI's check fails naming it, `.envrc` refuses to load shellops without one
  and names the way back, and `.ops/README.md` says what the folder holds.
  Nothing is lost when it goes: `lib/` is the source, and `ops compile`
  rebuilds the bundle from it.
- `lib/self/bundle` packs and unpacks, shellops's own concern beside the
  rest of its self-management, with the LZW as awk programs beside it;
  `lib/compile` lowers into a work tree and packs it; `cli/compile` gains `--unpacked` and loses `--shims`;
  `lib/compile/shim.sh.template` goes.
- The pre-commit hook runs the whole compile on every commit and stages the
  bundle, so a deleted plugin leaves the bundle in the same commit.
- A consumer's pipeline changes nothing: the creatures base job runs `ops
  install` from the submodule, whose bundle and unpacker are one commit.
- ADR 000010's tracked output is the bundle. ADR 000013's tree is complete
  once unpacked, and its shim is withdrawn. ADR 000037's folder is derived.
  ADR 000015, 000016 and 000017 lose the shim they build on; each carries a
  dated note, and OPS-1033 takes up what they decided.

## Amended 2026-09-19

ADR 000035 has the bundle carry one thing beside engine output: the owner's
seed, the number its OPX ids are drawn from. An owner with no type plugin
carries a bundle holding that seed, and a lost bundle comes back from `lib/`
in everything but the seed, which is tracked for that reason.
