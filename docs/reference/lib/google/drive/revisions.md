# lib/google/drive/revisions.sh (fragment)

Drive revisions: the history a file keeps once it is updated in place,
listed, read, kept, and a past version exported.

Every google__drive__update_file_content adds a revision, newest last in the
listing. Google purges a binary file's unkept revisions thirty days after
newer content arrives, and keepForever holds one back; a Google type
keeps its history on its own, and answers a keep without the field. A
past version of a Google type has no bytes of its own either, so it is
read through the revision's export links, one per format the file takes.

There is no delete, on purpose: a deleted revision is gone for good, with
no trash to recover it from, so the verb stays absent rather than under a
name that lies.

## Public functions

### `google__drive__list_revisions`

Prints the revisions of file $1 as the account in options $2, every page
joined, oldest first.

    google__drive__list_revisions 1OtM "$opts"  ->  [{"id":"1","modifiedTime":"2026-09-02T…","lastModifyingUser":{…},"keepForever":false,…},…]

### `google__drive__get_revision`

Prints revision $2 of file $1 as the account in options $3.

    google__drive__get_revision 1OtM 3 "$opts"  ->  {"id":"3","modifiedTime":"2026-09-09T…","keepForever":false,…}

### `google__drive__keep_revision`

Keeps revision $2 of binary file $1 past the thirty days Google would
purge it after, as the account in options $3, and prints the revision.
Google holds at most two hundred revisions of one file this way.

    google__drive__keep_revision 1Pdf 3 "$opts"  ->  {"id":"3","keepForever":true,…}

### `google__drive__export_revision`

Exports revision $2 of Google-type file $1 as $3 (text/csv or the xlsx
type) to path $4 as the account in options $5: how a tracker is compared
against last week's. A format the revision does not take is refused
before any download.

    google__drive__export_revision 1OtM 3 text/csv week_ago.csv "$opts"

## Private functions

- `__google__drive__revisions__fields`
- `__google__drive__revisions__export_link`

