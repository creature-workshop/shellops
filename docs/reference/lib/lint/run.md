# lib/lint/run.sh (module)

Running the checks over a listing of files.

Every check runs and prints its findings before the verdict, so one run shows
everything there is to fix. A check that lint.json holds to new lines only
(`added_only`) is skipped in a full sweep and named once at the end, so nobody
wonders where it went.

## Public functions

### `lint__run`

Runs the checks named in <selected> -- every check when it is empty -- over
the files in <listing>. Each check gets <opts> and only the files it reads.
When <opts>.added_only is true every check runs and only its findings on
added lines count; otherwise the checks <opts>.config lists under
`added_only` are skipped and named.

Returns 0 when every check that ran found nothing, 1 otherwise. Findings go to
stderr as each check prints them.

Usage: lint__run <opts> <selected> <listing>

## Private functions

- `__lint__run__one`
- `__lint__run__whole`
- `__lint__run__on_added_lines`
- `__lint__run__added_lines`
- `__lint__run__added_line_keys`
- `__lint__run__is_selected`
- `__lint__run__is_deferred`

