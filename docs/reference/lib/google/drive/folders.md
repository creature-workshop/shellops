# lib/google/drive/folders.sh (fragment)

Drive folders: created, listed, renamed, moved and trashed, found or made
by name under a parent, and a path walked from a shared drive's root to
the id at its end.

A folder is a file of the folder type, so it is read, renamed, moved and
trashed the way a file is; what is its own is the listing of its
children and the walk. A path names one file per segment under the one
before, starting at the drive, whose id is also its root folder's, and
the walk fails on a segment that names nothing or two things rather than
pick one. There is no delete here, as there is none for a file.

## Public functions

### `drive_create_folder`

Creates a folder named $1 under parent $2 as the account in options $3
and prints it.

    drive_create_folder "2026 Q4" 1M3D "$opts"  ->  {"id":"1Fld…","name":"2026 Q4","mimeType":"application/vnd.google-apps.folder",…}

### `drive_list_children`

Prints the files and folders directly under folder $1 as the account in
options $2, trashed ones left out.

    drive_list_children 1M3D "$opts"  ->  [{"id":"1OtM…","name":"Job Targets (BIZ-29)",…},…]

### `drive_rename_folder`

Renames folder $1 to $2 as the account in options $3 and prints it.

### `drive_move_folder`

Moves folder $1 under parent $2 as the account in options $3, out of the
parent it is under now, and prints it.

### `drive_trash_folder`

Moves folder $1 to the trash as the account in options $2, with
everything under it; drive_restore_file brings it back.

### `drive_ensure_folder`

Prints the id of the folder named $2 under parent $1 as the account in
options $3, creating it when there is none, so a caller placing files
never branches on whether the folder exists; two folders of the name
are refused.

    drive_ensure_folder 1M3D "2026 Q4" "$opts"  ->  1Fld…

### `drive_resolve_path`

Prints the id at the end of path $2, segments separated by slashes,
walked from the root of shared drive $1 as the account in options $3,
one lookup per segment; an empty path is the root itself.

    drive_resolve_path 0ADTr "business-development/Job Targets (BIZ-29)" "$opts"  ->  1OtM…

## Private functions

- `__google__drive__folders__fields`
- `__google__drive__folders__step`

