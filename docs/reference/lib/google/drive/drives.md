# lib/google/drive/drives.sh (fragment)

Shared drives: the ones the account can see, listed and read, and the
business drive found by its name once a run.

A shared drive owns its files, so a search narrowed to one, or a path
walked from its root, starts from the drive's id. The business drive is
the one the trackers live on: its name comes from the options'
business_drive, else GOOGLE_BUSINESS_DRIVE, and the id that name resolves
to is kept in a cache file beside the token's, so no caller carries the
raw id and no run looks it up twice. A drive keeps its id for life, so
the cache only misleads once a different drive takes the name, which
google__drive__forget_drives answers.

## Public functions

### `google__drive__cache`

Prints the file the drives found by name are kept in: GOOGLE_DRIVE_CACHE
when set, else google-drives.json in the shellops cache directory.

### `google__drive__forget_drives`

Forgets every drive found by name, so the next lookup asks Google again.

### `google__drive__list_drives`

Prints the shared drives the account can see as the account in options
$1, every page joined into one array.

    google__drive__list_drives "$opts"  ->  [{"id":"0ADTr…","name":"kernelle-soft"}]

### `google__drive__get_drive`

Prints shared drive $1 as the account in options $2.

    google__drive__get_drive 0ADTr "$opts"  ->  {"id":"0ADTr…","name":"kernelle-soft"}

### `google__drive__business_drive`

Prints the id of the business drive as the account in options $1, found
by name the first time and read from the cache after.

    google__drive__business_drive "$opts"  ->  0ADTr0e9bzGxtUk9PVA

## Private functions

- `__google__drive__drives__cached`
- `__google__drive__drives__cached_id`
- `__google__drive__drives__remember`
- `__google__drive__drives__fields`
- `__google__drive__drives__business_name`
- `__google__drive__drives__id_named`

