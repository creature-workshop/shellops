# lib/pandoc/fixtures.sh (fragment)

Fixtures for the pandoc domain: a markdown document with front matter, and a
pandoc LaTeX template carrying the definitions a rendered body relies on, each
a real file under fixtures/.

## Public functions

### `pandoc__fixture_markdown`

Copies the fixture markdown document into directory $1, creating it, and
prints the document's path.

### `pandoc__fixture_template`

Copies the fixture pandoc template into directory $1, creating it, and prints
the template's path.

## Private functions


