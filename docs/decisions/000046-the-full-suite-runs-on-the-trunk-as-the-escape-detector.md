# ADR.46: The full suite runs on the trunk once per landing, as the escape detector, and a landing run runs the selection alone

- Status: approved
- Date: 2026-09-24
- Merge request: https://gitlab.creature-workshop.com/ksoft/shellops/-/merge_requests/551
- Implementation: OPS-257

## Context

Phase 1 of test selection ran the impacted selection beside the full suite
on every landing run, and the escape check judged each run: a full-suite
failure the selection would have skipped was a would-be escape, a mapping
bug filed as a ticket. The gate out of phase 1 is twenty clean narrowed runs
in a row with the safety invariants built. OPS-257 records the invariants
done, the scorecard's streak crossing the gate on 2026-09-24, and the hand
tally of escape-free landings since 2026-09-07 well past it.

With the full suite on every landing run, the selection saves no one any
time: the run waits on the suite either way. And once selection gates, the
full suite's job changes: it is no longer the gate but the check on the
gate, and a check on a gate belongs after the gate has decided.

The unit suite's job also skipped itself when a diff touched no bash. A
detector that skips is a gap: a jq program, a fixture or a testmap edit can
break a bats test without a line of bash changing.

## Decision

- A landing run runs the selection, `shellops/testing/impacted`, and no
  full suite. The selection is the gate on a merge request.
- The full suite runs on the trunk: the bats unit suite, the engine and
  doctest suites, and the coverage floor read off them, on every push to the
  default branch and in a pipeline a person starts by hand, never in a
  merge-request pipeline. The `.rules--trunk` preset says so.
- It runs whole, on every landing, whatever the landing changed. The
  bash-changes gate is gone with the job it served.
- `shellops/testing/escapes` runs on the trunk after the full suite. It
  collects the landed review's record from the review's head pipeline, the
  way the scorecard's collector reads a merged review
  ([ADR.30@shellops](000030-a-merged-review-is-read-off-its-head-pipeline.md)),
  joins this pipeline's reports against it, and a failure the selection did
  not run is an escape: a comment on the merged review, a ticket, and the
  verdict on the record, kept as the job's artifact.
- The testmap says `"dispatch": true`: label-driven dispatch gates, and
  every record written from here says so.
- The phase is one include, `.gitlab-ci/testing/phase.yml`, choosing a collection
  under `.gitlab-ci/testing/phases/`: `shadow.yml` binds the full-suite jobs to
  every landing run and carries the review-pipeline check, `gating.yml`
  binds them to the trunk and carries the landed check. Going back to
  shadow is that line and the testmap switch.

## Consequences

- A merge request lands on its selection; a red full suite on the trunk
  retracts nothing. It stops certification instead: the candidate needs
  every trunk check green, so the merge earns no dev tag until the escape
  is fixed
  ([ADR.44@shellops](000044-certification-runs-off-the-trunk.md)).
- The landing run is shorter by the full suite, and the trunk pays it once
  per landing.
- The scorecard's clean-streak line reads verdicts off a review's own
  pipeline, which carries none from here: the judged copy sits on the trunk
  pipeline. The phase-3 gate is read from escape tickets until the collector
  reads the trunk pipeline too (OPS-1315).
- A consumer still in phase 1 keeps the review-pipeline check: the action
  without `--landed` is unchanged.
- A landing that drops the engine under the coverage floor goes red on the
  trunk rather than on its landing run.
