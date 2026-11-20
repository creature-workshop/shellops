#!/bin/sh

: <<'FRAGMENT'
Prints the modes of every camera of the Linux machine it runs on. It is
plain sh and needs v4l2-ctl, and nothing of shellops, so that it runs on
any machine a shell reaches.

A record is a line with the camera's id, as xplat's lister prints it, then
what v4l2-ctl lists for the device, then a line that ends the record:

  camera	/dev/v4l/by-id/usb-Example_Cam-video-index0
  ioctl: VIDIOC_ENUM_FMT
  ...
  camera-end
FRAGMENT

: <<'PUB_FUN'
Prints a record for every video device that has a by-id name, which is the
id xplat gives a camera.
PUB_FUN
devices__camera__linux__probe() {
  for __devices__camera__linux__probe__device in /dev/v4l/by-id/*; do
    if [ -e "$__devices__camera__linux__probe__device" ]; then
      printf 'camera\t%s\n' "$__devices__camera__linux__probe__device"
      v4l2-ctl --device "$__devices__camera__linux__probe__device" --list-formats-ext 2>&1 || true
      printf 'camera-end\n'
    fi
  done
}
