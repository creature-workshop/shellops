# lib/google/drive/changes.sh (fragment)

Drive changes: what happened in a shared drive since a token was taken,
so a scheduled pass learns a tracker moved without listing the drive.

A token names a point in a drive's history. google__drive__changes_start_token
prints the current one; google__drive__list_changes reads every change after a
token and prints the token to read from next time. The caller keeps that
token beside the id of what it watches, since a token is the caller's
place and never state inside the client. A token older than the window
Google keeps, or not one Google gave, is refused with a note to take a
fresh start token.

## Public functions

### `google__drive__changes_start_token`

Prints the token that names now in the history of shared drive $1, or of
the account's own drive when $1 is empty, as the account in options $2:
the point the first google__drive__list_changes reads from.

    google__drive__changes_start_token "$drive" "$opts"  ->  4821

### `google__drive__list_changes`

Prints every change in shared drive $2, or the account's own drive when
$2 is empty, after token $1 as the account in options $3, as {changes,
token}: the changes oldest first, each {fileId, time, removed, file:
{name, mimeType, modifiedTime, parents, trashed}}, and the token to read
from next time. A file trashed is a change whose file says trashed; a
file gone from the account's view is one that says removed, with no file
beside it.

    google__drive__list_changes 4821 "$drive" "$opts"  ->  {"changes":[{"fileId":"1OtM…","time":"2026-09-10T…","removed":false,"file":{…}}],"token":"4830"}

## Private functions

- `__google__drive__changes__in_drive`
- `__google__drive__changes__page_fields`
- `__google__drive__changes__list_query`
- `__google__drive__changes__token_refused`
- `__google__drive__changes__refuse`
- `__google__drive__changes__page`

