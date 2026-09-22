# lib/google/drive/permissions.sh (fragment)

Drive permissions: who can see or work on a file, listed, granted,
changed and withdrawn.

A permission is one grant on one file: to a user or group by email, to a
domain, or to anyone with the link, as reader, commenter, writer or
fileOrganizer. On a shared drive that is a different thing from
membership of the drive, which every verb here leaves alone: a member
sees every file through the drive, and a grant here reaches one file,
usually someone outside the drive. A member's grant shows in the listing
as inherited, sharing with a member answers that grant, and Google
refuses to change or withdraw it here. Sharing a shared-drive file with
anyone is refused unless the grant says anyone_on_shared_drive, since a
link that opens the business drive's file to the world is rarely meant.
Withdrawing a grant loses nothing a human cannot give back, so unlike a
file it may be undone here.

## Public functions

### `google__drive__list_permissions`

Prints the permissions on file $1 as the account in options $2, every
page joined into one array.

    google__drive__list_permissions 1OtM "$opts"  ->  [{"id":"0123…","type":"user","role":"commenter","emailAddress":"someone@example.com",…},…]

### `google__drive__share`

Grants $2 on file $1 as the account in options $3 and prints the
permission. A grant names a type (user, group, domain or anyone) and a
role (reader, commenter, writer or fileOrganizer), with email for a user
or group and domain for a domain; notify says whether Drive mails the
person and message what it says.

    google__drive__share 1OtM "$(@obj '.type' user '.email' someone@example.com '.role' commenter '.notify' false)" "$opts"  ->  {"id":"0123…","type":"user","role":"commenter","emailAddress":"someone@example.com"}

### `google__drive__update_permission`

Changes permission $2 on file $1 to role $3 as the account in options $4
and prints it.

    google__drive__update_permission 1OtM 0123 writer "$opts"  ->  {"id":"0123…","type":"user","role":"writer",…}

### `google__drive__unshare`

Withdraws permission $2 from file $1 as the account in options $3; the
inverse of google__drive__share, and undone by sharing again.

## Private functions

- `__google__drive__permissions__fields`
- `__google__drive__permissions__on_shared_drive`
- `__google__drive__permissions__refuse_open_link`
- `__google__drive__permissions__given`
- `__google__drive__permissions__body`
- `__google__drive__permissions__share_query`

