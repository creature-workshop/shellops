#!/bin/sh

: <<'MODULE'
The pages of a PDF rendered as images with poppler's pdftoppm. A repository
that commits the renders beside its PDFs shows, in a merge request, what
changed on each page.
MODULE

: <<'PUB_FUN'
Renders each page of the PDF $1 as a PNG at the stem $2. It replaces the
pages rendered at that stem before, so a PDF that lost a page loses that
page's render too. pdftoppm names each file <stem>-<page>.png, and pads the
page number to the width of the page count.

    poppler__render_pages build/report/report.pdf snapshots/report/page
      ->  snapshots/report/page-1.png, snapshots/report/page-2.png

args:
  $1  The PDF
  $2  The stem: the path of a render without its page number and extension
  $3  The options ({dpi}), all of them optional; dpi is 110 when not given
PUB_FUN
poppler__render_pages() {
  __poppler__render_pages__options="${3:-}"
  [ -n "$__poppler__render_pages__options" ] || @obj __poppler__render_pages__options
  @option __poppler__render_pages__dpi "$__poppler__render_pages__options" 'dpi' 110

  mkdir -p "$(dirname "$2")"
  rm -f "$2"-*.png
  pdftoppm -r "$__poppler__render_pages__dpi" -png "$1" "$2" >&2
}
