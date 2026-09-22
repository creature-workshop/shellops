#!/bin/sh

import "$SHELLOPS_DIR/lib/kinds/api.sh"

: <<'DOC'
A module a widget imports on its way in: it scans the gadget kind under the
directory KINDS_NESTED_ROOT names, in the middle of the widget scan that is
importing it.
DOC

kinds__scan gadget "$KINDS_NESTED_ROOT" "summary" "summary"
