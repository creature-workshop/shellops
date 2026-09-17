# rollup.jq -- the rollout numbers the scorecard reads, aggregated from the
# run records: how many runs narrowed or ran in full, how much the narrowed
# ones left out, what that saved against the full-suite baseline, the reason
# most runs gave, how many config edits selected because they only added, how
# many tests flaked, and the clean streak the phase gate reads.
#
# Input: the records (array, oldest first). Output: the scorecard's rollout
# block.
#
# Narrowed and full-suite runs are counted apart because they answer different
# questions: the narrowed ones say how much a selection leaves out, the
# full-suite ones say what leaving nothing out costs. A quantity no record
# measures is null, never 0.

def narrowed:
  map(select(.selection.mode == "selected"));

def full:
  map(select(.selection.mode == "full_suite"));

# The runs selection left something out of: narrowed to some tests, or inert
# with nothing to run. A full-suite run left nothing out and claims nothing.
def selective:
  map(select(.selection.mode != "full_suite"));

def counted(f):
  map(f) | map(select(. != null));

def total_of(f):
  counted(f)
  | if length == 0 then null
    else add
    end;

def mean(f):
  counted(f)
  | if length == 0 then null
    else ((add / length) | round)
    end;

# Wall clock the narrowed runs did not spend, measured against what a full-suite
# run of the same repo cost. Each narrowed run is credited the difference, floored
# at zero: a narrowed run that somehow ran longer did not save negative time.
def floor_at_zero:
  if . < 0 then 0
  else .
  end;

def saved($baseline):
  if $baseline == null then null
  else
    map(($baseline - .run.duration_seconds) | floor_at_zero)
    | add // 0
  end;

# Which reason the most runs gave. Actionable in a way the raw map is not: runs
# going wide because an area is tagged full_suite is the design working, and runs
# going wide on mapping drift is the mapping asking to be fixed. Ties break on the
# reason's name, so the answer is stable across runs of this filter.
def top_reason($counts):
  ($counts | to_entries | sort_by([.value, .key]) | last)
  | if . == null then null
    else {reason: .key, runs: .value}
    end;

def ratio($selected; $total):
  if $selected == null or $total == null or $total == 0 then null
  else (($selected / $total) * 10000 | round) / 10000
  end;

# The figures the block is built from, each read off the whole record set.
def selected_tests:
  narrowed | total_of(.selection.selected);

def selectable_tests:
  narrowed | total_of(.selection.total);

def baseline_seconds:
  full | mean(.run.duration_seconds);

def reasons:
  map(.selection.reason)
  | group_by(.)
  | map({key: .[0], value: length})
  | from_entries;

def failed_runs:
  map(select(.run.status == "failed")) | length;

# The runs that changed the testing config and still selected, because the
# edit only added: what config_changed no longer costs.
def additive_config_runs:
  map(select(.selection.config_edit == "additive")) | length;

def flaky_tests:
  map(.suites[] | .flaky // 0) | add // 0;

# The escape check's verdict on a run: the record carries the escapes it
# found, none or some, once the check reached one. A run without a verdict is
# neither clean nor an escape, so it neither extends the streak nor ends it.
def judged:
  has("escapes");

def escaped:
  judged and (.escapes | length > 0);

def clean:
  judged and (.escapes | length == 0);

# The runs after the newest one with an escape: every run, when none has one.
def since_last_escape:
  (map(escaped) | rindex(true)) as $last
  | if $last == null then .
    else .[$last + 1:]
    end;

# The phase gate's count: the narrowed and inert runs judged clean since the
# last escape. A widened run is not evidence either way, so it neither counts
# nor breaks the streak; only an escape restarts it.
def clean_streak:
  since_last_escape | selective | map(select(clean)) | length;

def last_escape_at:
  map(select(escaped)) | last | .run.started_at;

def escape_runs:
  map(select(escaped)) | length;

def escapes:
  map(.escapes // [] | length) | add // 0;

def unverdicted_runs:
  selective | map(select(judged | not)) | length;

def seconds_saved:
  baseline_seconds as $baseline
  | narrowed
  | saved($baseline);

{
  runs: length,
  selected_runs: (narrowed | length),
  full_suite_runs: (full | length),
  failed_runs: failed_runs,
  reasons: reasons,
  top_reason: top_reason(reasons),
  additive_config_runs: additive_config_runs,
  selected_tests: selected_tests,
  selectable_tests: selectable_tests,
  selection_ratio: ratio(selected_tests; selectable_tests),
  flaky_tests: flaky_tests,
  escapes: escapes,
  escape_runs: escape_runs,
  last_escape_at: last_escape_at,
  clean_streak: clean_streak,
  unverdicted_runs: unverdicted_runs,
  seconds: (total_of(.run.duration_seconds) // 0),
  full_suite_baseline_seconds: baseline_seconds,
  seconds_saved: seconds_saved
}
