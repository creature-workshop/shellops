#!/usr/bin/env bash

import "$SHELLOPS_DIR/lib/devices/camera/api.sh"

:<<'DOC'
The camera class: a video capture device. lib/devices/camera/api.sh says how
its records are read; see lib/devices/_kind.sh for what the methods mean.
DOC
@device.camera() {
  :<<'FUN'
Says what a camera is, in one line.
FUN
  @summary() {
    println "A video capture device, with the modes it records in."
  }

  :<<'FUN'
Prints the xplat class a camera has.
FUN
  @class() {
    println camera
  }

  :<<'FUN'
Prints the camera probe for the OS $1, a program in plain sh, or nothing
when the class has no probe for that OS. A caller runs it on the machine
it asks, with sh.
FUN
  @probe() {
    devices__camera__probe "$1"
  }

  :<<'FUN'
Prints the class's devices from the xplat devices $1 of its xplat class and the
file $2, which has what the probe printed, as a struct array.
FUN
  @read() {
    devices__camera__read "$1" "$2"
  }

  :<<'FUN'
Prints the id of the camera $1.
FUN
  @identity() {
    devices__camera__identity "$1"
  }

  :<<'FUN'
Prints the camera $1 in one line: its model and its id.
FUN
  @describe() {
    devices__camera__describe "$1"
  }
}
