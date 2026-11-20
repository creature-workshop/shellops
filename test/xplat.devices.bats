#!/usr/bin/env bats
# Covers xplat's device listing (lib/xplat/devices/api.sh) on a file that
# has what a lister prints: one camera, two displays, and one line that is
# not a record.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/xplat/devices/api.sh"
  FIXTURE="$SHELLOPS_DIR/lib/xplat/devices/devices.fixture.txt"
}

@test "xplat__devices__read: reads every device record in order and passes over other lines" {
  run xplat__devices__read "$FIXTURE"
  assert_success
  @pluck ids "$output" '.id'
  assert_equal "$(json_of "$ids")" '["/dev/v4l/by-id/usb-Example_Cam_0001-video-index0","HDMI-1","eDP-1"]'
}

@test "xplat__devices__read: a device has the OS it is registered with, its class, id, model and node" {
  run xplat__devices__read "$FIXTURE"
  assert_success
  @get camera "$output" '.[0]'
  assert_equal "$(json_of "$camera")" '{"os":"linux","class":"camera","id":"/dev/v4l/by-id/usb-Example_Cam_0001-video-index0","model":"Example Cam","node":"/dev/video2"}'
}

@test "xplat__devices__read: a device with no model or node has them empty" {
  run xplat__devices__read "$FIXTURE"
  assert_success
  @get display "$output" '.[2]'
  assert_equal "$(json_of "$display")" '{"os":"linux","class":"display","id":"eDP-1","model":"","node":""}'
}

@test "xplat__devices__read: answers with an empty array for a file with no records" {
  : > "$BATS_TEST_TMPDIR/nothing.txt"
  run xplat__devices__read "$BATS_TEST_TMPDIR/nothing.txt"
  assert_success
  assert_equal "$(json_of "$output")" '[]'
}

@test "xplat__devices__of_class: keeps the devices of one class" {
  run xplat__devices__of_class "$(xplat__devices__read "$FIXTURE")" display
  assert_success
  @pluck ids "$output" '.id'
  assert_equal "$(json_of "$ids")" '["HDMI-1","eDP-1"]'
}

@test "xplat__devices__classes: gives the keys of classes.yaml" {
  run xplat__devices__classes
  assert_success
  assert_equal "$(json_of "$output")" '["camera","display","keyboard","microphone","mouse","speaker"]'
}

@test "xplat__devices__program: is plain sh for linux and for darwin" {
  xplat__devices__program linux > "$BATS_TEST_TMPDIR/linux.sh"
  xplat__devices__program darwin > "$BATS_TEST_TMPDIR/darwin.sh"
  run sh -n "$BATS_TEST_TMPDIR/linux.sh"
  assert_success
  run sh -n "$BATS_TEST_TMPDIR/darwin.sh"
  assert_success
}

@test "xplat__devices__program: ends with one call for each class, with what classes.yaml says for the OS" {
  run xplat__devices__program linux
  assert_success
  assert_line "xplat__devices__linux__list_class 'display' 'drm/card*-*' 'attribute status connected' 'connector' 'edid' ''"
  assert_equal "$(println "$output" | grep -c "^xplat__devices__linux__list_class '")" 6
}

@test "xplat__devices__program: calls only for the classes it is given" {
  run xplat__devices__program darwin mouse
  assert_success
  assert_equal "$(println "$output" | grep "^xplat__devices__darwin__list_class '")" "xplat__devices__darwin__list_class 'mouse' 'ioreg IOHIDDevice' 'PrimaryUsagePage 1 PrimaryUsage 2' 'VendorID,ProductID,SerialNumber' 'Product' ''"
}

@test "xplat__devices__program: has no call for a class that classes.yaml does not have" {
  run xplat__devices__program linux telescope
  assert_success
  refute_line --partial "xplat__devices__linux__list_class '"
}

@test "xplat__devices__program: prints nothing for an OS it has no lister for" {
  run xplat__devices__program plan9
  assert_success
  assert_output ""
}

@test "xplat__devices__list: gives this machine's devices, each registered with this machine's OS" {
  import "$SHELLOPS_DIR/lib/xplat/api.sh"
  run xplat__devices__list
  assert_success
  @filter elsewhere "$output" silt__text_is_not .os "$(xplat__os)"
  assert_equal "$(json_of "$elsewhere")" '[]'
}

@test "xplat__devices__list: gives only the devices of the classes it is given" {
  run xplat__devices__list display
  assert_success
  @filter others "$output" silt__text_is_not .class display
  assert_equal "$(json_of "$others")" '[]'
}
