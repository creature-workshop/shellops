# lib/targets/forge-branch.sh (fragment)

What the forge-branch target does (forge-branch.target.op.sh beside this
file): moves a branch on a remote to the commit that earned the rung (ADR
000020). The branch is created when the remote has none, force-moved under a
lease when it does, and left alone when it is already there. Before an
existing branch moves, the provenance rule has to vouch for every commit it
holds and the target does not, a version record the climb rewrote in place
vouched for by the files a release writes (ADR 000034); one it cannot stops
the move, named with its SHA (ADR 000021).

## Private functions

- `__targets__forge_branch__reach`
- `__targets__forge_branch__move`
- `__targets__forge_branch__refuse_unless_vouched`

