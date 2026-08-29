# rollup.jq -- aggregate testing metrics records into the rollout numbers.
#
# Input: the records (array). Output: the scorecard's rollout block.
#
# Narrowed and full-suite runs are counted apart because they answer different
# questions: the narrowed ones say how much a selection leaves out, the
# full-suite ones say what leaving nothing out costs. A quantity no record
# measures is null, never 0.

def selected_runs: map(select(.selection.mode == "selected"));
def full_runs: map(select(.selection.mode == "full_suite"));

def counted(f): map(f) | map(select(. != null));
def total_of(f): counted(f) | if length == 0 then null else add end;

def mean(f):
  counted(f)
  | if length == 0 then null else ((add / length) | round) end;

# Wall clock the narrowed runs did not spend, measured against what a full-suite
# run of the same repo cost. Each narrowed run is credited the difference, floored
# at zero: a narrowed run that somehow ran longer did not save negative time.
def saved($baseline):
  if $baseline == null then null
  else map(($baseline - .run.duration_seconds) | if . < 0 then 0 else . end) | add // 0
  end;

# Which reason the most runs gave. Actionable in a way the raw map is not: runs
# going wide because an area is tagged full_suite is the design working, and runs
# going wide on mapping drift is the mapping asking to be fixed. Ties break on the
# reason's name, so the answer is stable across runs of this filter.
def top_reason($counts):
  ($counts | to_entries | sort_by([.value, .key]) | last)
  | if . == null then null else {reason: .key, runs: .value} end;

def ratio($selected; $total):
  if $selected == null or $total == null or $total == 0 then null
  else (($selected / $total) * 10000 | round) / 10000
  end;

. as $records
| ($records | selected_runs) as $narrowed
| ($records | full_runs) as $full
| ($narrowed | total_of(.selection.selected)) as $selected
| ($narrowed | total_of(.selection.total)) as $total
# A deferred full-suite run left execution to the pipeline's dedicated jobs, so
# its duration measures nothing and stays out of the baseline.
| ($full | map(select(.selection.deferred != true)) | mean(.run.duration_seconds)) as $baseline
| ($records | map(.selection.reason) | group_by(.) | map({key: .[0], value: length}) | from_entries) as $reasons
| {
    runs: ($records | length),
    selected_runs: ($narrowed | length),
    full_suite_runs: ($full | length),
    failed_runs: ($records | map(select(.run.status == "failed")) | length),
    reasons: $reasons,
    top_reason: top_reason($reasons),
    selected_tests: $selected,
    selectable_tests: $total,
    selection_ratio: ratio($selected; $total),
    seconds: ($records | total_of(.run.duration_seconds) // 0),
    full_suite_baseline_seconds: $baseline,
    seconds_saved: ($narrowed | saved($baseline))
  }
