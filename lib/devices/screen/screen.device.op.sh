#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/devices/screen/api.sh"

:<<'DOC'
The screen class: a monitor the desktop is shown on. lib/devices/screen/api.sh
says how its records are read; see lib/devices/_kind.sh for what the
methods mean.
DOC
@device.screen() {
  :<<'FUN'
Says what a screen is, in one line.
FUN
  @summary() {
    println "A monitor the desktop is shown on."
  }

  :<<'FUN'
Prints the xplat class a screen has.
FUN
  @class() {
    println display
  }

  :<<'FUN'
Prints the screen probe for the OS $1, a program in plain sh, or nothing
when the class has no probe for that OS. A caller runs it on the machine
it asks, with sh.
FUN
  @probe() {
    devices__screen__probe "$1"
  }

  :<<'FUN'
Prints the class's devices from the xplat devices $1 of its xplat class and the
file $2, which has what the probe printed, as a struct array.
FUN
  @read() {
    devices__screen__read "$1" "$2"
  }

  :<<'FUN'
Prints the id of the screen $1.
FUN
  @identity() {
    devices__screen__identity "$1"
  }

  :<<'FUN'
Prints the screen $1 in one line: its model and its id.
FUN
  @describe() {
    devices__screen__describe "$1"
  }
}
