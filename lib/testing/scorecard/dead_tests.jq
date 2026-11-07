# Explicit test entries (the manifest's per-area .tests overrides) that name
# nothing in the tracked tree, as an array of {area, suite, entry} findings.
#
# Input: two documents, a blank line between them: the areas object (pre-attach, so .tests
#        is exactly what the manifest declared), then the tracked tree,
#        repo-relative ([<file>, ...]).
#
# An entry with a glob metacharacter lives when any tracked file matches it
# component-wise (the shell's expansion rule); a literal lives when a tracked
# file is the entry or sits under it, so an entry naming a directory of tests
# still counts. Every area x suite x entry is judged in this one pass.

include "testing";

# True when some tracked file satisfies the entry.
def alive($files):
  . as $entry
  | if has_glob_chars
    then any($files[]; matches_path_glob($entry))
    else any($files[]; . as $file | covers($entry; $file))
    end;

input as $files
| [ to_entries[]
  | .key as $area
  | (.value | normalized_tests)
  | to_entries[]
  | .key as $suite
  | (.value // [])[]
  | select(alive($files) | not)
  | { area: $area, suite: $suite, entry: . }
]
