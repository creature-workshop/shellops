# lib/lint/decisions/form.sh (fragment)

The one-page form of a decision record, for a repository that asks for it.

A repository opts in by naming the form in lint.json:

  { "decisions": { "folder": "adrs", "form": "one-page" } }

A one-page record's name carries its number padded to six digits, unless
lint.json says otherwise. It opens on the title "# ADR.<n>: <the decision>",
carrying its own number without leading zeros. Its header has Status, Date and
Merge request lines, and its status is approved or names the record that
superseded it. Its sections are Context, Decision and Consequences, in that
order. It cites another record as a link whose text is ADR.<n>@<repository>.
Its prose, from the Context heading to the end, fits a page: 450 words unless
lint.json says otherwise, with fenced examples and figure lines free.

Each part of the form is a check of its own, so a finding names the one rule a
record broke. In a repository that names no form, every check here passes
every file.

## Public functions

### `lint__decisions__form__shape`

Prints a finding for each part of the one-page shape a record among
<files...> is missing: the title carrying its number, the header lines, the
three sections in order.

  lint__decisions__form__shape "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:1: the header has no "- Date:" line

Returns 0 when every record has the shape, 1 otherwise.

Usage: lint__decisions__form__shape <opts> <files...>

### `lint__decisions__form__status`

Prints a finding for each record among <files...> whose Status line says
anything but approved, or superseded by a linked record. A record is merged by
being approved, so one that says proposed is wrong the moment it lands.

  lint__decisions__form__status "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:3: the status is "approved", or "superseded by" and a link to the ADR that did

Returns 0 when every record's status stands, 1 otherwise.

Usage: lint__decisions__form__status <opts> <files...>

### `lint__decisions__form__number_width`

Prints a finding for each record among <files...> whose number is not padded
to the width <opts>.config gives, six digits by default.

  lint__decisions__form__number_width "$opts" adrs/0007-fragments/adr.md
    ->  adrs/0007-fragments/adr.md:1: the record's number is written with 6 digits: 000007

Returns 0 when every record's number has the width, 1 otherwise.

Usage: lint__decisions__form__number_width <opts> <files...>

### `lint__decisions__form__citations`

Prints a finding for each citation of a decision record, in a record among
<files...>, that is not a link whose text is ADR.<n>@<repository>.

  lint__decisions__form__citations "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:22: link the citation: ADR.34@tool

Returns 0 when every citation is a link in that form, 1 otherwise.

Usage: lint__decisions__form__citations <opts> <files...>

### `lint__decisions__form__page`

Prints a finding for each record among <files...> whose prose runs past the
page <opts>.config allows.

  lint__decisions__form__page "$opts" adrs/000007-fragments/adr.md
    ->  adrs/000007-fragments/adr.md:1: 512 words of prose; a page is 450

Returns 0 when every record fits its page, 1 otherwise.

Usage: lint__decisions__form__page <opts> <files...>

### `lint__decisions__form__is_record`

Prints true when <path> names a decision record under <folder>, false
otherwise.

  lint__decisions__form__is_record adrs adrs/000007-fragments/adr.md  ->  true
  lint__decisions__form__is_record adrs adrs/template/adr.md        ->  false
  lint__decisions__form__is_record adrs README.md                   ->  false

Usage: lint__decisions__form__is_record <folder> <path>

## Private functions

- `__lint__decisions__form__each`

