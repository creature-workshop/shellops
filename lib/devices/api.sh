#!/bin/sh

import \
  "$SHELLOPS_DIR/lib/devices/_kind.sh" \
  "$SHELLOPS_DIR/lib/devices/camera/api.sh" \
  "$SHELLOPS_DIR/lib/devices/plain/api.sh" \
  "$SHELLOPS_DIR/lib/devices/screen/api.sh"

: <<'MODULE'
Devices: what a machine has plugged in, one class of device at a time.

xplat lists a machine's devices in the same words on every OS
(lib/xplat/devices/api.sh). A class of device is built on that list: it
takes the devices of one xplat class and adds what only that xplat class has,
such as the modes a camera records in.

A class of device is a plugin of kind device (lib/kinds/api.sh says how a
kind loads): a file named <name>.device.op.sh defining @device.<name>()
with these methods:

  @summary             What the class's devices are, in one line.
  @class               Prints the xplat class of the class's devices.
  @probe <os>          Prints the class's probe for the OS, as xplat names
                       it: a program in plain sh that prints what xplat's
                       program does not, for each device of the class on
                       the machine it runs on. Prints nothing when the
                       class has no probe for that OS.
  @read <devices> <file>
                       Prints the class's devices as a struct array: the
                       xplat devices <devices> of the class's xplat class, each
                       with what the class's probe printed for it in the
                       file. Lines of the file that are not this class's
                       records are passed over.
  @identity <device>   Prints the text that tells one device of the class
                       from the others on its machine.
  @describe <device>   Prints the device in one line, for a person.

The classes: camera, an xplat camera with its modes, screen, an xplat
display that the desktop is shown on, and microphone, speaker, keyboard
and mouse, which are the xplat devices of those xplat classes with nothing
added. Importing this module loads every class under lib/.

A caller asks a machine for all of its devices in one round trip: it runs
devices__program there, keeps what that prints in a file, and reads the
file with devices__found.

  devices__program "$(xplat__os_of_kernel "$(ssh box uname -s)")" | ssh box sh -s > "$file"
  devices__found "$file"
    ->  {camera: [{os: linux, class: camera, id: /dev/v4l/by-id/usb-Example_Cam-video-index0, ...}],
          screen: [{os: linux, class: display, id: HDMI-1, model: EXA Example Monitor}]}
MODULE
