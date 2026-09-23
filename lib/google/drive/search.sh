#!/bin/sh
# shellcheck disable=SC2119  # bare @obj is the structs empty constructor

import \
  "$SHELLOPS_DIR/lib/google/api.sh" \
  "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'FRAGMENT'
Drive search: the files that match criteria named one by one, rather than
a hand-written query.

A search takes a struct of criteria: name, name_contains, mime_type,
parent, modified_after, full_text, trashed and drive_id. Each given one
becomes a clause of the query Drive reads, quoted and escaped here, and
trashed files stay out unless asked for. A drive_id narrows the search to
that shared drive; without one every drive the account can see is
searched. The files come back under the fields the options name, else
file.fields, every page joined into one array.
FRAGMENT

__google__drive__search__DIR="$SHELLOPS_DIR/lib/google/drive"

: <<'PUB_FUN'
Prints the query Drive reads for criteria $1.

    google__drive__search_query "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)"  ->  name = 'Job Targets (BIZ-29)' and '1M3D' in parents and trashed = false
PUB_FUN
google__drive__search_query() {
  @jq "$__google__drive__search__DIR/search_query.jq" "$1" -r
}

: <<'FUN'
Prints the corpus a search over criteria $1 reads: the one shared drive
drive_id names, else every drive the account can see.
FUN
__google__drive__search__corpus() {
  __google__drive__search__corpus__drive="$(@get "$1" '.drive_id' '')"
  if @defined "$__google__drive__search__corpus__drive"; then
    @obj '.corpora' drive '.driveId' "$__google__drive__search__corpus__drive"
  else
    @obj '.corpora' allDrives
  fi
}

: <<'FUN'
Prints the parameters a search over criteria $1 sends as the account in
options $2: the query, the corpus, and the fields each file answers
with.
FUN
__google__drive__search__parameters() {
  __google__drive__search__parameters__q="$(google__drive__search_query "$1")"
  __google__drive__search__parameters__corpus="$(__google__drive__search__corpus "$1")"
  __google__drive__search__parameters__fields="$(@get "$2" '.fields' "$(google__fields "$__google__drive__search__DIR/file.fields")")"
  __google__drive__search__parameters__query="$(@set "$__google__drive__search__parameters__corpus" '.q' "$__google__drive__search__parameters__q")"
  @set "$__google__drive__search__parameters__query" '.fields' "$__google__drive__search__parameters__fields"
}

: <<'PUB_FUN'
Prints the files matching criteria $1 as the account in options $2, every
page joined into one array.

    google__drive__search "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)" "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)",…}]
PUB_FUN
google__drive__search() {
  __google__drive__search__query="$(__google__drive__search__parameters "$1" "$2")"
  google__paginate drive files "$__google__drive__search__query" files "$2"
}

: <<'PUB_FUN'
Prints the one file matching criteria $1 as the account in options $2, or
fails naming the query when none or several do: for the caller that knows
what it is looking for and must not guess between two.

    google__drive__find_one "$(@obj '.name' "Job Targets (BIZ-29)" '.parent' 1M3D)" "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)",…}
PUB_FUN
google__drive__find_one() {
  __google__drive__find_one__files="$(google__drive__search "$1" "$2")" || return 1
  __google__drive__find_one__count="$(@len "$__google__drive__find_one__files")"
  if [ "$__google__drive__find_one__count" -eq 0 ]; then
    error "drive: nothing matches $(google__drive__search_query "$1")"
    return 1
  fi
  if [ "$__google__drive__find_one__count" -gt 1 ]; then
    error "drive: $__google__drive__find_one__count files match $(google__drive__search_query "$1"); expected one"
    return 1
  fi
  @first "$__google__drive__find_one__files"
}
