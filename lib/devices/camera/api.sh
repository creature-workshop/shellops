#!/bin/sh

import "$SHELLOPS_DIR/lib/structs/api.sh"

: <<'MODULE'
The camera class of device: an xplat camera with the modes it records in.

A camera is the device xplat lists, with every mode added. A mode has the
four-letter code of its pixel format, its size and its frame rate:

  {os: linux, class: camera, id: /dev/v4l/by-id/usb-Example_Cam-video-index0,
    model: Example Cam, node: /dev/video2,
    modes: [{format: MJPG, size: 1920x1080, framerate: 30}]}

A video device that records nothing, such as the metadata node of a
camera, has no modes.
MODULE

# CONST: The awk program that adds the modes a camera probe printed to the cameras xplat listed.
__devices__camera__READ="$SHELLOPS_DIR/lib/devices/camera/camera.awk"

: <<'PUB_FUN'
Prints the camera probe for the OS $1, as xplat names it: a program in
plain sh that is the functions that probe on that OS, then the call that
runs them. Prints nothing when there is no camera probe for that OS.

  devices__camera__probe linux | ssh box sh -s > "$file"
PUB_FUN
devices__camera__probe() {
  __devices__camera__probe__file="$SHELLOPS_DIR/lib/devices/camera/$1/_probe.sh"
  if [ -f "$__devices__camera__probe__file" ]; then
    cat "$__devices__camera__probe__file"
    println "devices__camera__${1}__probe"
  fi
}

: <<'PUB_FUN'
Prints the xplat cameras $1, a struct array, each with the modes that the
file $2 has for it. The file has what a camera probe printed. A camera the
file has no record for has no modes.
PUB_FUN
devices__camera__read() {
  @run_awk __devices__camera__read__out "$__devices__camera__READ" "$1" --arg transcript_file "$2" || return 1
  println "$__devices__camera__read__out"
}

: <<'PUB_FUN'
Prints what tells the camera $1 from the others on its machine: its id.
PUB_FUN
devices__camera__identity() {
  @get __devices__camera__identity__out "$1" '.id'
  println "$__devices__camera__identity__out"
}

: <<'PUB_FUN'
Prints the camera $1 in one line.

  ->  Example Cam at /dev/v4l/by-id/usb-Example_Cam-video-index0
PUB_FUN
devices__camera__describe() {
  @get __devices__camera__describe__model "$1" '.model'
  @get __devices__camera__describe__id "$1" '.id'
  println "$__devices__camera__describe__model at $__devices__camera__describe__id"
}
