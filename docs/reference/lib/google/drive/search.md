# lib/google/drive/search.sh (fragment)

Drive search: the files that match criteria named one by one, rather than
a hand-written query.

A search takes a struct of criteria: name, name_contains, mime_type,
parent, modified_after, full_text, trashed and drive_id. Each given one
becomes a clause of the query Drive reads, quoted and escaped here, and
trashed files stay out unless asked for. A drive_id narrows the search to
that shared drive; without one every drive the account can see is
searched. The files come back under the fields the options name, else
file.fields, every page joined into one array.

## Public functions

### `google__drive__search_query`

Prints the query Drive reads for criteria $1.

    google__drive__search_query "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)"  ->  name = 'Job Targets (BIZ-29)' and '1M3D' in parents and trashed = false

### `google__drive__search`

Prints the files matching criteria $1 as the account in options $2, every
page joined into one array.

    google__drive__search "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)" "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)",…}]

### `google__drive__find_one`

Prints the one file matching criteria $1 as the account in options $2, or
fails naming the query when none or several do: for the caller that knows
what it is looking for and must not guess between two.

    google__drive__find_one "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)" "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)",…}

## Private functions

- `__google__drive__search__corpus`
- `__google__drive__search__parameters`

