# Reads what a screen probe printed and prints the screens as a list, in
# the order of their records: for each, the OS it is registered with, the
# class display, the name the desktop has for its connector as its id, and
# the model its monitor reports. Lines that are not screen records are
# passed over.
#
# Input: any document; the program reads none of it. The argument
# transcript_file names the file that has what the probe printed, and the
# argument os is the OS every screen is given.
#
#   @run_awk screens screen.awk "$any" --arg transcript_file "$file" --arg os linux
#     -> [{os: linux, class: display, id: HDMI-1, model: EXA Example Monitor}]

function main(line) {
  tree_line(line)
}

function read_transcript(file, __line, __fields) {
  while ((getline __line < file) > 0) {
    split(__line, __fields, "\t")
    if (__fields[1] == "screen") {
      keep_screen(__fields[2], __fields[3])
    }
  }
  close(file)
}

function keep_screen(connector, model) {
  screen_count++
  screen_connector[screen_count] = connector
  screen_model[screen_count] = model
}

function print_screens(__i) {
  if (screen_count == 0) {
    print "0.:list"
    return
  }
  for (__i = 1; __i <= screen_count; __i++) {
    print_open(0, __i - 1, "map")
    print_str(1, "os", arg("os"))
    print_str(1, "class", "display")
    print_str(1, "id", screen_connector[__i])
    print_str(1, "model", screen_model[__i])
  }
}

BEGIN {
  ROOT = tree_open()
}

END {
  if (REFUSED) {
    exit 1
  }

  read_transcript(arg("transcript_file"))
  print_screens()
}

{ main($0) }
