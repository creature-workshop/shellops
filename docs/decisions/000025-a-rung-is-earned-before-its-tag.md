# 000025 — A rung is earned before its tag is minted

2026-09-10

## Context

ADR 000023 says a forge runs a SHA before it shows it, and ADR 000020 says
which forges each rung reaches. Two places the check could sit: on the
promotion after it, reading the runs the previous tag collected, or on the tag
itself, as its price. With the check after, a tag can name a SHA that failed
somewhere and the failure is felt one rung later; with the check as the price,
a tag means the SHA passed everywhere the rung reaches. The cost of the price
is that a promotion's pipeline waits on the forges it reaches before it can
tag; a dev merge waits on nothing but the box.

The other way round was weighed: a workflow on each target forge, dispatched
from the box, that fetches the candidate from the box, runs it and tags on
green. A rung that reaches two forges still needs the box to join two answers
before it can mint, every hosted runner then holds a read token for the box,
and a dispatched run's status attaches to the ref it was dispatched on rather
than the SHA it fetched, so the forge shows a green run for a commit it does
not hold. Either way the forge fetches a ref that names the one SHA being
proven.

## Decision

A commit earns a rung by passing on every forge the rung reaches, each forge
running it itself, and the tag is minted only then. A promotion is a merge
into main, so the internal duo runs the candidate as it runs any merge, the
box on its pipeline and Forgejo off the mirror. The promotion pipeline pushes
the same SHA to `candidate` on each forge the rung adds, the branch of ADR
000020 that names no rung, waits for the runs there, and on green mints the
tag on the version record, moves the rung's branches and pushes the tag. On
red no tag is minted and no rung's branch moves: the merge stands on main,
`candidate` stays where it is until the next one, the next merge plans the
same version again, and the failure is cross-reported where the merge is
read.

- dev is earned by the box's pipeline.
- alpha is earned by the box and Forgejo.
- beta is earned by the internal duo and the staging duo.
- rc is earned by everything beta needs, and by the public duo.
- stable is earned by a person and by no forge: the launch readiness review
  on the promotion's merge request, the release notes and the changeset read
  against what was promised, in scope and on time, so that what a consumer
  was told they would get is what ships. The approval on that merge request
  is the gate; a promotion the reviewer does not approve is closed. No
  candidate runs, and none is needed: a stable promotion is refused unless
  main stands at the rc tag, so the stable SHA differs from the rc's by the
  promotion's own commits alone and the rc's runs are its runs. Anything
  landed since goes through rc again.

A refusal names the forge, the SHA and the run's URL. `ops promote` checks
what it can before opening the merge request, the previous rung's recorded
runs and, at stable, that main is at the rc; create-release checks the same
again before the tag.

## Consequences

- create-release waits on the pushes and the runs (OPS-677); `ops promote`
  opens the merge request and pre-checks it (OPS-520).
- A failed candidate leaves no tag and no moved branch; the dev tag stays
  cheap and uncoupled.
- The release notes are the artifact of the stable gate. Generating them in
  CI (OPS-496) and the checklist a person walks (OPS-498) are what make the
  gate cheap enough to hold every time.
- A branch named for a rung never points at a SHA that failed its rung.
  `candidate` may, and on the public duo that failure is public; nobody
  consumes `candidate`, and a public record of candidates failing is what a
  maintained project looks like.
