# lib/testing/scorecard/summary.sh (module)

The scorecard as the short markdown a comment carries.

The terminal report is a wall of rows for whoever asked for it; a comment is
read by someone who did not ask, so the summary says only what would change a
decision: whether the mapping is complete, how narrow selection is running, and
what it is buying. Everything else stays in the report the summary points at.

  testing__scorecard__summary           the scorecard as markdown
  testing__scorecard__findings          the findings behind its counts, as list lines
  testing__scorecard__findings_section  those lines under a heading, or nothing

Usage:
  import "$SHELLOPS_DIR/lib/testing/scorecard/summary.sh"

  testing__scorecard__summary "$(testing__scorecard__scorecard)"

## Public functions

### `testing__scorecard__summary`

Renders a scorecard struct as markdown on stdout.

args:
  $1  The scorecard (from testing__scorecard__scorecard)

Usage: testing__scorecard__summary "$scorecard"

Example, this repo over a month of recorded runs:

  ## Test selection

  **Mapping:** 67 areas, complete

  - unmapped files: 0
  - missing area paths: 0
  - dead test entries: 0
  - orphan tests: 0
  - untested areas: 0
  - undeclared directories (advisory): 0
  - trace gaps (advisory): 3
  - suites reaching out of tree unmarked (advisory): 0

  **Rollout:** 24 runs (19 selected, 5 full suite)

  - selection ratio: 7.3%
  - time saved: 105m
  - flaky tests (passed on retry): 0
  - most common selection reason: impacted_areas (19 runs)
  - confidence: 16 of 20 narrowed & inert runs in a row without missed failures since the escape at 2026-09-05T22:16:00Z
  - narrowed & inert runs without a verdict: 0

The trace-gaps and reaching-suites lines appear once a traced full run has
left a map: files a test was seen reading that a change to would not select
it, and suites whose tests were seen reaching an address or a program the
trace cannot follow without the config saying so. The reason
line says which branch of the dispatch decision dominated:
"impacted_areas (19 runs)" reads as selection mostly narrowing, while
"no_labels (19 runs)" would read as most MRs never getting labeled -- wide
runs whose fix is labeling, not the resolver. The confidence line is the
phase gate read off the block: the narrowed and inert runs judged clean since
the last would-be escape, against the count the gate asks for.

| Argument | Meaning |
| --- | --- |
| `$1` | The scorecard (from testing__scorecard__scorecard) |

### `testing__scorecard__findings`

The findings behind a scorecard's gap counts as markdown list lines, one per
finding grouped by category; nothing when the mapping is clean. The summary
says only counts, which is right for a comment nobody asked for; a red or
yellow verdict is the one case where the lines change a decision, so the
comment it leaves carries these under the summary.

  testing__scorecard__findings "$scorecard"
  -> - unmapped files: `stray.sh` (1)
     - orphan tests (`unit`): `spec/lexer_spec.sh`

args:
  $1  The scorecard (from testing__scorecard__scorecard)

| Argument | Meaning |
| --- | --- |
| `$1` | The scorecard (from testing__scorecard__scorecard) |

### `testing__scorecard__findings_section`

The findings under a **Findings** heading, preceded by a blank line, or
nothing at all when there are none, so a caller appends it to the summary
without checking first.

args:
  $1  The scorecard (from testing__scorecard__scorecard)

| Argument | Meaning |
| --- | --- |
| `$1` | The scorecard (from testing__scorecard__scorecard) |

## Private functions

- `__testing__scorecard__summary__mapping`
- `__testing__scorecard__summary__verdict`
- `__testing__scorecard__summary__rollout`

