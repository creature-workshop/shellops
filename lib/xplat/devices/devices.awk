# Reads what a device lister printed and prints the devices as a list, in
# the order of their records: for each, the OS it is registered with, its
# class, its id, its model and its node. Lines that are not device records
# are passed over.
#
# Input: any document; the program reads none of it. The argument
# transcript_file names the file that has what the lister printed.
#
#   @run_awk devices devices.awk "$any" --arg transcript_file "$file"
#     -> [{os: linux, class: display, id: HDMI-1, model: Example Monitor, node: ""}]

function main(line) {
  tree_line(line)
}

function read_transcript(file, __line, __fields) {
  while ((getline __line < file) > 0) {
    split(__line, __fields, "\t")
    if (__fields[1] == "device") {
      keep_device(__fields[2], __fields[3], __fields[4], __fields[5], __fields[6])
    }
  }
  close(file)
}

function keep_device(os, class, id, model, node) {
  device_count++
  device_os[device_count] = os
  device_class[device_count] = class
  device_id[device_count] = id
  device_model[device_count] = model
  device_node[device_count] = node
}

function print_devices(__i) {
  if (device_count == 0) {
    print "0.:list"
    return
  }
  for (__i = 1; __i <= device_count; __i++) {
    print_device(__i)
  }
}

function print_device(number) {
  print_open(0, number - 1, "map")
  print_str(1, "os", device_os[number])
  print_str(1, "class", device_class[number])
  print_str(1, "id", device_id[number])
  print_str(1, "model", device_model[number])
  print_str(1, "node", device_node[number])
}

BEGIN {
  ROOT = tree_open()
}

END {
  if (REFUSED) {
    exit 1
  }

  read_transcript(arg("transcript_file"))
  print_devices()
}

{ main($0) }
