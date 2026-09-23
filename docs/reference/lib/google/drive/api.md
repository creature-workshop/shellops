# lib/google/drive/api.sh (module)

Drive files: create, read, update in place, update metadata, trash.

A file keeps its id and URL through google__drive__update_file_content, so a tracker
edited from a shell keeps every comment thread and every link that points
at it. Metadata is Google's File resource as a struct (name, parents,
mimeType, description, trashed): a caller passes the fields it sets and
reads the fields it asks for. Uploads go as multipart or media bodies of
5 MB or less, the ceiling Google puts on a single request.

There is no permanent delete, on purpose. The service account is a Content
manager on the shared drive, a role Google refuses that call, so an agent
can only trash and a human Manager empties the trash. Promoting the
account is a separate decision with its own caution; until then the verb
stays absent rather than aliased to trash under a name that lies.

## Public functions

### `google__drive__content_type`

Prints the content type Drive is told for local file $1, from its
extension.

    google__drive__content_type job_targets.csv  ->  text/csv

### `google__drive__create_file`

Uploads local file $1 as a new Drive file described by metadata $2 (name,
parents, and mimeType to convert into a Google type) as the account in
options $3, and prints the file. A name absent from the metadata is the
local file's.

    google__drive__create_file job_targets.csv "$(@obj '.parents' "$(@arr "$folder")" '.mimeType' "$DRIVE_SPREADSHEET_MIME")" "$opts"  ->  {"id":"1OtM…","name":"job_targets.csv","mimeType":"application/vnd.google-apps.spreadsheet",…}

### `google__drive__create_native`

Creates a Google-type file named $1 of type $2 (a Sheet, a Doc) under
parent $3 as the account in options $4, and prints it. A Google type has
no bytes to upload, so this is one metadata request; a file with bytes
goes through google__drive__create_file.

    google__drive__create_native "Pipeline Outreach (BIZ-18)" "$DRIVE_SPREADSHEET_MIME" "$folder" "$opts"  ->  {"id":"19wK…","name":"Pipeline Outreach (BIZ-18)","mimeType":"application/vnd.google-apps.spreadsheet",…}

### `google__drive__get_file`

Prints the metadata of file $1 as the account in options $2, the fields
the options ask for.

    google__drive__get_file 1OtM "$opts"  ->  {"id":"1OtM…","name":"Job Targets (BIZ-29)","mimeType":"application/vnd.google-apps.spreadsheet",…}

### `google__drive__download_file`

Downloads the bytes of file $1 to path $2 as the account in options $3.
Only a file with content downloads; a Google type is exported instead.

### `google__drive__update_file_content`

Replaces the content of file $1 with local file $2 as the account in
options $3, keeping the id and the URL, and prints the file. A CSV sent to
a Sheet replaces its first tab.

    google__drive__update_file_content 1OtM job_targets.csv "$opts"  ->  {"id":"1OtM…","modifiedTime":"2026-09-09T…","webViewLink":"https://docs.google.com/…",…}

### `google__drive__update_file`

Updates the metadata of file $1 from patch $2 as the account in options $3
and prints the file. A patch is the File resource's writable fields (name,
description, mimeType, trashed) plus addParents and removeParents, which
move the file and travel as parameters rather than in the body.

    google__drive__update_file 1OtM "$(@obj '.name' 'Job Targets (BIZ-29)' '.addParents' "$folder" '.removeParents' "$old")" "$opts"

### `google__drive__trash_file`

Moves file $1 to the trash as the account in options $2, where anyone
with access can restore it for thirty days; the one removal an agent
makes.

### `google__drive__restore_file`

Brings file $1 back from the trash as the account in options $2, the
inverse of google__drive__trash_file.

## Private functions

- `__google__drive__content_types`
- `__google__drive__multipart`
- `__google__drive__fields`
- `__google__drive__lift_parents`

