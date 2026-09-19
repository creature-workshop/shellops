# lib/releases/record.sh

*Undocumented.*

## Public functions

### `releases__record__trailer`

Prints the trailer a record of <version> carries, the line the release
commit's message ends with.

  releases__record__trailer 1.2.0-rc.1  ->  Release-Record: 1.2.0-rc.1

Usage: releases__record__trailer <version>

### `releases__record__at`

Prints the version the record at <ref> carries, and nothing when <ref> is no
record: a commit whose message carries no such trailer. Non-zero when <ref>
resolves to no commit.

  releases__record__at main  ->  1.2.0-rc.1
  releases__record__at main  ->  (nothing, for a merge at the tip)

Usage: releases__record__at <ref>

### `releases__record__base_of`

Prints the commit a merge request rebases onto when the line stands at
<ref>: the record's parent when <ref> is a record, since the record is the
release job's to rewrite and its parent is the last merge; <ref>'s own
commit otherwise. Non-zero when <ref> resolves to no commit.

  releases__record__base_of main  ->  7d681d79...   (the merge under the record)

Usage: releases__record__base_of <ref>

### `releases__record__files_only_drift`

Prints true when <ref_a> and <ref_b> hold the same files outside the release
files, so a base tested at one is tested at the other, and false otherwise.
Non-zero when either ref resolves to none.

  releases__record__files_only_drift 1.2.0-beta.1 main  ->  true

Usage: releases__record__files_only_drift <ref_a> <ref_b>

## Private functions


