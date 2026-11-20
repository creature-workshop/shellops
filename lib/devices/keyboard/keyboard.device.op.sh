#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/devices/plain/api.sh"

:<<'DOC'
The keyboard class: an input device the OS says is a keyboard, as xplat lists it. The class adds
nothing to its xplat class; see lib/devices/_kind.sh for what the methods mean.
DOC
@device.keyboard() {
  :<<'FUN'
Says what a keyboard is, in one line.
FUN
  @summary() {
    println "An input device the OS says is a keyboard."
  }

  :<<'FUN'
Prints the xplat class a keyboard has.
FUN
  @class() {
    println keyboard
  }

  :<<'FUN'
Prints nothing: the class has no probe for any OS.
FUN
  @probe() {
    :
  }

  :<<'FUN'
Prints the xplat devices $1 of the xplat class, a struct array, as they are.
FUN
  @read() {
    devices__plain__read "$1"
  }

  :<<'FUN'
Prints the id of the keyboard $1.
FUN
  @identity() {
    devices__plain__identity "$1"
  }

  :<<'FUN'
Prints the keyboard $1 in one line: its model and its id.
FUN
  @describe() {
    devices__plain__describe "$1"
  }
}
