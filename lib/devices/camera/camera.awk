# Prints the cameras it reads, each with the modes a camera probe printed
# for it: the four-letter code of the pixel format, the size and the frame
# rate of every mode v4l2-ctl listed. A camera the probe printed no record
# for has no modes.
#
# Input: the xplat cameras, a list. The argument transcript_file names the
# file that has what the probe printed; lines outside a camera's record
# are passed over.
#
#   @run_awk cameras camera.awk "$xplat_cameras" --arg transcript_file "$file"
#     -> [{os: linux, class: camera, id: /dev/v4l/by-id/usb-Example_Cam-video-index0,
#           model: Example Cam, node: /dev/video2,
#           modes: [{format: MJPG, size: 1920x1080, framerate: 30}]}]

function main(line) {
  tree_line(line)
}

function read_transcript(file, __line) {
  while ((getline __line < file) > 0) {
    read_record(__line)
  }
  close(file)
}

function read_record(line, __fields) {
  if (in_camera) {
    read_camera_line(line)
    return
  }
  split(line, __fields, "\t")
  if (__fields[1] == "camera") {
    open_camera(__fields[2])
  }
}

function open_camera(id) {
  in_camera = 1
  camera = id
  mode_count[camera] = 0
  format = ""
  size = ""
}

function read_camera_line(line) {
  if (line == "camera-end") {
    in_camera = 0
  } else if (line ~ /^[[:space:]]*\[[0-9]+\]: '/) {
    format = format_code(line)
  } else if (line ~ /^[[:space:]]*Size: Discrete /) {
    size = discrete_size(line)
  } else if (line ~ /^[[:space:]]*Interval: Discrete /) {
    keep_mode(format, size, frame_rate(line))
  }
}

function keep_mode(mode_format, mode_size, mode_rate, __at) {
  __at = ++mode_count[camera]
  kept_format[camera, __at] = mode_format
  kept_size[camera, __at] = mode_size
  kept_rate[camera, __at] = mode_rate
}

# "[0]: 'MJPG' (Motion-JPEG, compressed)"  ->  MJPG
function format_code(line) {
  match(line, /'[^']+'/)
  return substr(line, RSTART + 1, RLENGTH - 2)
}

# "Size: Discrete 1920x1080"  ->  1920x1080
function discrete_size(line) {
  sub(/^.*Discrete /, "", line)
  return line
}

# "Interval: Discrete 0.033s (30.000 fps)"  ->  30
function frame_rate(line) {
  match(line, /\([0-9.]+ fps\)/)
  return substr(line, RSTART + 1, RLENGTH - 6) + 0
}

function print_cameras(__device, __number) {
  if (NODE_FIRST[ROOT] == 0) {
    print "0.:list"
    return
  }
  for (__device = NODE_FIRST[ROOT]; __device != 0; __device = NODE_NEXT[__device]) {
    print_camera(__device, __number++)
  }
}

function print_camera(device, number, __member, __id, __i) {
  print_open(0, number, "map")
  for (__member = NODE_FIRST[device]; __member != 0; __member = NODE_NEXT[__member]) {
    print_node(__member, 1, NODE_KEY[__member])
  }
  __id = text_of(member(device, "id"))
  print_open(1, wrap("modes"), "list")
  for (__i = 1; __i <= mode_count[__id]; __i++) {
    print_mode(__id, __i)
  }
}

function print_mode(id, at) {
  print_open(2, at - 1, "map")
  print_str(3, "format", kept_format[id, at])
  print_str(3, "size", kept_size[id, at])
  print 3 "." wrap("framerate") ":" number_type(kept_rate[id, at]) "=" kept_rate[id, at]
}

# The type SILT has for a number: int for a whole one, float otherwise.
function number_type(value) {
  return value == int(value) ? "int" : "float"
}

BEGIN {
  ROOT = tree_open()
}

END {
  if (REFUSED) {
    exit 1
  }

  read_transcript(arg("transcript_file"))
  print_cameras()
}

{ main($0) }
