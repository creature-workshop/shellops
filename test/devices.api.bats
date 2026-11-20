#!/usr/bin/env bats
# Covers the device kind (lib/devices/api.sh) and its classes on a file that
# has what devices__program prints: xplat's records for two video devices
# of one camera, two displays, a keyboard, a mouse and a headset, which is
# a microphone and a speaker, then the modes of the first video device and
# the two screens the desktop is shown on.

setup() {
  load helpers/setup.bash

  import "$SHELLOPS_DIR/lib/devices/api.sh"
  FIXTURE="$SHELLOPS_DIR/lib/devices/devices.fixture.txt"
}

@test "devices__names: lists the classes in load order" {
  run devices__names
  assert_success
  assert_equal "$(json_of "$output")" '["camera","keyboard","microphone","mouse","screen","speaker"]'
}

@test "devices__class: a camera is an xplat camera and a screen is an xplat display" {
  assert_equal "$(devices__class camera) $(devices__class screen)" "camera display"
}

@test "devices__found camera: has every xplat camera, as xplat listed it" {
  run devices__found "$FIXTURE"
  assert_success
  @get first "$output" '.camera[0]'
  @get identity "$first" '.id'
  @get rest "$first" '.model'
  @get os "$first" '.os'
  @get node "$first" '.node'
  assert_equal "$os $identity $rest $node" "linux /dev/v4l/by-id/usb-Example_Cam_0001-video-index0 Example Cam /dev/video2"
  @get cameras "$output" '.camera'
  @len count "$cameras"
  assert_equal "$count" "2"
}

@test "devices__found camera: adds every mode with its format code, size and frame rate" {
  run devices__found "$FIXTURE"
  assert_success
  @get mode "$output" '.camera[0].modes[0]'
  assert_equal "$(json_of "$mode")" '{"format":"MJPG","size":"3840x2160","framerate":60}'
}

@test "devices__found camera: a video device that records nothing has no modes" {
  run devices__found "$FIXTURE"
  assert_success
  @get modes "$output" '.camera[1].modes'
  assert_equal "$(json_of "$modes")" '[]'
}

@test "devices__found screen: has the screens the desktop is shown on, under the desktop's names" {
  run devices__found "$FIXTURE"
  assert_success
  @get screens "$output" '.screen'
  assert_equal "$(json_of "$screens")" '[{"os":"linux","class":"display","id":"HDMI-1","model":"EXA Example Monitor"},{"os":"linux","class":"display","id":"eDP-1","model":"EXA Example Panel"}]'
}

@test "devices__found: a class that adds nothing has the xplat devices of its xplat class, as xplat listed them" {
  run devices__found "$FIXTURE"
  assert_success
  @get mice "$output" '.mouse'
  assert_equal "$(json_of "$mice")" '[{"os":"linux","class":"mouse","id":"Example_Mouse_0001","model":"Example Mouse","node":"/dev/input/event7"}]'
}

@test "devices__found: a device xplat lists under two xplat classes is a device of both classes" {
  run devices__found "$FIXTURE"
  assert_success
  @get microphone "$output" '.microphone[0].id'
  @get speaker "$output" '.speaker[0].id'
  assert_equal "$microphone $speaker" "Headset Headset"
}

@test "devices__found: a file with no records has no device of any class" {
  : > "$BATS_TEST_TMPDIR/nothing.txt"
  run devices__found "$BATS_TEST_TMPDIR/nothing.txt"
  assert_success
  assert_equal "$(json_of "$output")" '{"camera":[],"keyboard":[],"microphone":[],"mouse":[],"screen":[],"speaker":[]}'
}

@test "devices__identity: a device is told apart by its id" {
  found="$(devices__found "$FIXTURE")"
  @get camera "$found" '.camera[0]'
  @get screen "$found" '.screen[0]'
  assert_equal "$(devices__identity camera "$camera")" "/dev/v4l/by-id/usb-Example_Cam_0001-video-index0"
  assert_equal "$(devices__identity screen "$screen")" "HDMI-1"
}

@test "devices__sha: is 64 hex digits, and the same for the same device every time" {
  found="$(devices__found "$FIXTURE")"
  @get camera "$found" '.camera[0]'
  sha="$(devices__sha camera "$camera")"
  assert_equal "${#sha}" "64"
  assert_equal "$(devices__sha camera "$camera")" "$sha"
}

@test "devices__sha: differs between two devices, between two classes with one id, and between two scopes" {
  found="$(devices__found "$FIXTURE")"
  @get first "$found" '.camera[0]'
  @get second "$found" '.camera[1]'
  @get microphone "$found" '.microphone[0]'
  @get speaker "$found" '.speaker[0]'
  @arr shas \
    "$(devices__sha camera "$first")" \
    "$(devices__sha camera "$second")" \
    "$(devices__sha microphone "$microphone")" \
    "$(devices__sha speaker "$speaker")" \
    "$(devices__sha camera "$first" kaitos)" \
    "$(devices__sha camera "$first" nataal)"
  @unique distinct "$shas"
  @len count "$distinct"
  assert_equal "$count" "6"
}

@test "devices__describe: prints the model and the id of the device" {
  found="$(devices__found "$FIXTURE")"
  @get camera "$found" '.camera[0]'
  @get screen "$found" '.screen[0]'
  assert_equal "$(devices__describe camera "$camera")" "Example Cam at /dev/v4l/by-id/usb-Example_Cam_0001-video-index0"
  assert_equal "$(devices__describe screen "$screen")" "EXA Example Monitor at HDMI-1"
  @get keyboard "$found" '.keyboard[0]'
  assert_equal "$(devices__describe keyboard "$keyboard")" "Example Keyboard at Example_Keyboard_0001"
}

@test "devices__program: is xplat's program and then the linux probe of every class that has one, each with its call" {
  run devices__program linux
  assert_success
  assert_line --partial "xplat__devices__linux__list_class 'mouse' "
  assert_line "devices__camera__linux__probe"
  assert_line "devices__screen__linux__probe"
}

@test "devices__program: is plain sh" {
  devices__program linux > "$BATS_TEST_TMPDIR/program.sh"
  run sh -n "$BATS_TEST_TMPDIR/program.sh"
  assert_success
}

@test "devices__program: prints nothing for an OS that has no lister and no probe" {
  run devices__program plan9
  assert_success
  assert_output ""
}

@test "devices__probe: prints nothing for an OS the class has no probe for" {
  run devices__probe camera plan9
  assert_success
  assert_output ""
}

@test "devices__probe: prints nothing for a class that adds nothing to its xplat class" {
  run devices__probe mouse linux
  assert_success
  assert_output ""
}
