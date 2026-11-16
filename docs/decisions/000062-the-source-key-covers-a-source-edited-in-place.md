# ADR.62: The source key covers the text of a source edited in place, so the compiled tree is never older than its sources

- Status: approved
- Date: 2026-11-16
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/712
- Implementation: OPS-1850

## Context

[ADR.47@shellops](000047-the-compiled-tree-is-derived-on-demand-and-never-tracked.md)
derives the compiled tree on demand and names it by its source key, a
checksum over the index entries of the compile's sources. The compile
reads each source's text from the working tree. So a source that was
edited and not staged kept its key, and the shell kept a tree made from
the earlier text. A tree compiled while a source was edited could also be
kept under the key of the staged text.

That was tolerable while the tree held seven type plugins. Lowering a
plugin of every kind (OPS-1502) would put about 77 plugins that people
edit every day behind the same key.

## Decision

The source key is a checksum over the index entries of the compile's
sources, and over the path and the text of each source whose file differs
from its entry. ADR.47 stands in everything else.

- A source that is edited gives another key. Undoing the edit gives the
  first key back.
- A source whose file is gone, and whose removal is not staged, leaves the
  key as it is. The compile lists its sources from the index and fails on
  a file that is gone, and a compile that fails stops every shell in the
  checkout from booting. Another key would make `rm` of a module do that
  until the removal is staged. The key already left such a source alone.
- A file the compile does not read never changes the key. A compile takes
  about three seconds, and an edit to a plugin of another kind, a schema
  or a fixture under `lib` changes nothing the compile writes.

## Consequences

- The shell compiles again after an edit, staged or not, so what runs is
  what is on disk.
- A source edited so that it no longer lowers stops the shell from
  booting, with the lowering's message naming the file. Every commit hook
  boots a shell, so such a source also fails the commit. The check reads
  the working tree's text, which is not the staged text when a file is
  partly staged.
- A checkout with nothing edited starts the same processes as before. Git
  also reads the status of each file under `lib`, about 3 ms for 700
  files. A checkout with a source edited starts one more awk and one more
  git.
- `ops compile` is still how a file the index does not hold is compiled.
- The compile's own awk programs are not sources, so a change to them
  alone does not change the key. That was so before this record, and
  KTLO-180 tracks it.
