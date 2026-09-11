# 000020 — On every forge a branch names a rung, and only ever moves

2026-09-10

## Context

shellops has three audiences, each on a pair of forges. The internal duo, the
box's GitLab and Forgejo, is where development happens. The staging duo, a
private repository on each public host, gitlab.com and github.com, is where a
beta runs those hosts' surfaces out of sight. The public duo, the public
repository on each host, is what a stranger sees. A reader on any forge is
shown a branch, not a tag, while every consumer of shellops pins it by tag, so
a branch here serves a reader, and `main` should mean the same thing on every
forge: the newest rung that forge's audience runs.

A branch is a ref holding one SHA. What makes it a lane or not is what is
allowed to happen to it. The two-lane shape was weighed and set aside: a
`latest` branch and a `stable` branch that both take merges, with promotion as
a merge between them. It buys a release review whose diff is the release, and
costs reconciliation on every crossing, the version files conflicting each
time, and a planner that knows which branch it is on. It earns its tax when
several people land on main daily and someone owns releases.

## Decision

A branch named for a rung points at the newest tag at or above that rung, and
the release job force-moves it there as each tag is minted. Nothing merges
into any of these branches and nothing merges out of them; the release job, as
the bot, is their only writer.

| forge set | branch | points at |
|---|---|---|
| internal duo | `main` | every merge; dev and alpha live here |
| internal duo | `staging` | the newest tag at or above beta |
| internal duo | `preview` | the newest tag at or above rc |
| internal duo | `released` | the newest stable tag |
| staging duo | `main` | the newest tag at or above beta |
| public duo | `preview` | the newest tag at or above rc |
| public duo | `main` | the newest stable tag |

So `main` on the public duo is released code and the default branch, with no
branch beside it to explain; `preview` there is the one place a stranger can
opt into a release candidate.

Every forge past the internal duo also carries `candidate`, which names no
rung: it points at the one SHA being proven for the next tag and moves when
the next candidate arrives (ADR 000025). A branch named for a rung never
points at a SHA that failed its rung; `candidate` may.

## Consequences

- `staging`, `preview` and `released` are created and protected on the box,
  force-pushable by the bot alone (OPS-519); the release action moves them
  under the check of ADR 000021 (OPS-673).
- A promotion pushes the tag and moves the branches on the forge set the rung
  reaches (ADRs 000026 and 000027).
- The hooks' protected list gains the three branches when the hotfix path
  arrives (OPS-523).
- The two-lane shape stays open. The move from one track to two is mechanical
  if the day comes that promotions need a review of their own.
