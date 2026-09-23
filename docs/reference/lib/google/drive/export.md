# lib/google/drive/export.sh (fragment)

Drive export: a Google-type file (a Doc, a Sheet, Slides) rendered as a
real file format. A Google type has no bytes of its own, so files.export
renders it; a file with bytes (a PDF the documents pipeline pushed)
downloads through google__drive__download_file instead, and the export listing
says which a file takes, so a caller never guesses.

Google caps an export at 10 MB. A refusal names Google's reason; past
the cap it says to read a Sheet through the range verbs instead.

## Public functions

### `google__drive__export_formats`

Prints the MIME types file $1 exports to as the account in options $2,
from the file's export links; a file with bytes of its own exports to
nothing.

    google__drive__export_formats 1OtM "$opts"  ->  ["application/pdf","text/csv",…]

### `google__drive__export_file`

Exports Google-type file $1 as $2 (text/csv, application/pdf, or the xlsx
type) to path $3 as the account in options $4. A refusal names its
reason; past Google's 10 MB cap it says to read a Sheet through the range
verbs instead.

    google__drive__export_file 1OtM text/csv job_targets.csv "$opts"

### `google__drive__export_pdf`

Exports Google-type file $1 to path $2 as the account in options $3 as
the PDF that gets sent: the proposal or one-pager a Doc holds.

    google__drive__export_pdf 1Doc proposal.pdf "$opts"

## Private functions

- `__google__drive__export__reason`
- `__google__drive__export__refuse`

