# The records with the shards of each sharded run folded into one record.
#
# A run that GitLab ran as several parallel jobs left one record per job,
# each naming its shard and the pipeline they share. A reader wants the run,
# not its parts: one record whose suite rows cover every shard's tests, whose
# counts are the shards' summed, and whose duration is the longest shard's,
# since the shards ran side by side. The folded record takes the first
# shard's place in the order, and a record that was never sharded passes
# through as it is.
#
# Input: the records (array, oldest first). Output: the same, folded.

def is_shard:
  .run.shard != null and .run.pipeline != null;

def measured:
  map(select(. != null));

def sum_or_null:
  measured | if length == 0 then null else add end;

def max_or_null:
  measured | if length == 0 then null else max end;

def union_or_null:
  measured | if length == 0 then null else add | unique end;

# A status over the parts: failed when any part failed.
def status_over(parts):
  if (parts | map(.status) | any(. == "failed")) then "failed" else "passed" end;

# The per-selector escapes of the shards, each selector's keys united.
def selector_escapes_over(parts):
  reduce (parts | map(.selector_escapes // {}) | .[] | to_entries[]) as $entry
    ({}; .[$entry.key] = ((.[$entry.key] // []) + $entry.value | unique));

# One suite's rows across the shards as the suite's one row.
def fold_rows:
  . as $rows
  | $rows[0]
  | .selected = ($rows | map(.selected) | sum_or_null)
  | .total = ($rows | map(.total) | max_or_null)
  | .duration_seconds = ($rows | map(.duration_seconds) | max_or_null)
  | .status = status_over($rows)
  | if ($rows | map(.tests) | any(. != null)) then .tests = ($rows | map(.tests) | union_or_null) else . end
  | if ($rows | map(.flaky) | any(. != null)) then .flaky = ($rows | map(.flaky) | sum_or_null) else . end;

# The shards of one run as the run's one record.
def fold_shards:
  sort_by(.run.shard.index)
  | . as $shards
  | $shards[0]
  | .run.shard = null
  | .run.started_at = ($shards | map(.run.started_at) | min)
  | .run.duration_seconds = ($shards | map(.run.duration_seconds) | max_or_null)
  | .run.status = status_over($shards | map(.run))
  | .selection.selected = ($shards | map(.selection.selected) | sum_or_null)
  | .selection.total = ($shards | map(.selection.total) | max_or_null)
  | .suites = ($shards | map(.suites[]) | group_by(.suite) | map(fold_rows))
  | if ($shards | map(.escapes) | any(. != null)) then .escapes = ($shards | map(.escapes) | union_or_null) else . end
  | if ($shards | map(.selector_escapes) | any(. != null)) then .selector_escapes = selector_escapes_over($shards) else . end;

def shards_of($pipeline):
  map(select(is_shard and .run.pipeline == $pipeline));

# Walks the records once, folding each pipeline's shards where its first
# shard sits and passing every other record through.
def folded:
  . as $records
  | reduce $records[] as $record ({out: [], folded: []};
      if ($record | is_shard | not) then .out += [$record]
      elif (.folded | index($record.run.pipeline)) != null then .
      else
        .out += [$records | shards_of($record.run.pipeline) | fold_shards]
        | .folded += [$record.run.pipeline]
      end)
  | .out;

folded
