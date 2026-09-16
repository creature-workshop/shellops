#!/usr/bin/env bash

import "$KINDS_NESTED_ROOT/gadgets.sh"

:<<'DOC'
The widget in the middle of the scan, whose import scans the gadget kind on
its way in, the way a target kind's import scans the ecosystems.
DOC
@widget.outer-b() {
  @summary() {
    printf 'Widget b, which brought the gadgets in.\n'
  }
}
