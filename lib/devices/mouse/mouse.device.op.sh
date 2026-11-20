#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/devices/plain/api.sh"

:<<'DOC'
The mouse class: an input device the OS says is a mouse, as xplat lists it. The class adds
nothing to its xplat class; see lib/devices/_kind.sh for what the methods mean.
DOC
@device.mouse() {
  :<<'FUN'
Says what a mouse is, in one line.
FUN
  @summary() {
    println "An input device the OS says is a mouse."
  }

  :<<'FUN'
Prints the xplat class a mouse has.
FUN
  @class() {
    println mouse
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
Prints the id of the mouse $1.
FUN
  @identity() {
    devices__plain__identity "$1"
  }

  :<<'FUN'
Prints the mouse $1 in one line: its model and its id.
FUN
  @describe() {
    devices__plain__describe "$1"
  }
}
