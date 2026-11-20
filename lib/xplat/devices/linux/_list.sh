#!/bin/sh

: <<'FRAGMENT'
Listing the devices of a Linux machine. The functions here import nothing
and are plain sh, so that xplat__devices__program can send them to a
machine that has no shellops. They read the kernel's device classes under
/sys/class and what udev knows about a device, so they need nothing that a
Linux machine with udev does not have.

Nothing here knows a class of device. xplat__devices__linux__list_class
lists the devices that one entry of classes.yaml describes, and the entry
has five texts:

  source  The folders under /sys/class that each are one candidate, as a
          pattern: video4linux/video*.
  where   What holds for the candidates that are devices of the class: a
          reader, its arguments, and the text it must print, where * is
          any text that is not empty.
  id      The reader that prints the device's id, and its arguments.
  model   The reader that prints the device's model.
  node    The reader that prints the file under /dev that reaches the
          device. It is empty for a class that has no such file.

A reader prints one fact about a candidate:

  attribute <file>    The text of that file in the candidate's folder.
  property <name>...  The first of those udev properties that the
                      candidate has.
  link <folder>       The name udev keeps in that folder under /dev for
                      the candidate, which stays when the port changes.
  child <pattern>     The first entry of the candidate's folder that the
                      pattern matches.
  connector           The folder's name without the graphics card:
                      HDMI-A-1 for card1-HDMI-A-1.
  edid                The name a monitor gives itself.
  sound-card-name     The name ALSA has for a sound card.

A record is one line, with a tab between its fields: the word device, the
OS the device is registered with, the device's class, its id, its model,
and its node:

  device	linux	camera	/dev/v4l/by-id/usb-Example_Cam-video-index0	Example Cam	/dev/video2
  device	linux	display	HDMI-A-1	Example Monitor	
FRAGMENT

: <<'PUB_FUN'
Prints a record for every device of one class, in the order of their ids.
A device that several candidates describe gets one record.

  xplat__devices__linux__list_class keyboard 'input/event*' 'property ID_INPUT_KEYBOARD 1' 'property ID_SERIAL ID_PATH' 'attribute device/name' 'property DEVNAME'
    ->  device	linux	keyboard	Example_Keyboard_0001	Example Keyboard	/dev/input/event17

args:
  $1  The class
  $2  The entry's source
  $3  The entry's where
  $4  The entry's id
  $5  The entry's model
  $6  The entry's node
PUB_FUN
xplat__devices__linux__list_class() {
  __xplat__devices__linux__candidates "$2" | while read -r __xplat__devices__linux__list_class__folder; do
    __xplat__devices__linux__record "$__xplat__devices__linux__list_class__folder" "$1" "$3" "$4" "$5" "$6"
  done | __xplat__devices__linux__one_of_each
}

: <<'FUN'
Prints the folders under /sys/class that the pattern $1 matches, one on a
line.
FUN
__xplat__devices__linux__candidates() {
  for __xplat__devices__linux__candidates__folder in /sys/class/$1; do
    if [ -e "$__xplat__devices__linux__candidates__folder" ]; then
      printf '%s%s\n' "$__xplat__devices__linux__candidates__folder" ''
    fi
  done
}

: <<'FUN'
Reads records on stdin and prints one for each class and id among them,
in the order of the class and the id.
FUN
__xplat__devices__linux__one_of_each() {
  __xplat__devices__linux__one_of_each__tab="$(printf '\t')"
  sort -u -t "$__xplat__devices__linux__one_of_each__tab" -k 3,4
}

: <<'FUN'
Prints the record of the candidate whose folder is $1, when the where
text holds for it, and nothing otherwise.

args:
  $1  The candidate's folder
  $2  The class
  $3  The entry's where
  $4  The entry's id
  $5  The entry's model
  $6  The entry's node
FUN
__xplat__devices__linux__record() {
  if [ "$(__xplat__devices__linux__misses "$1" "$3")" -eq 0 ]; then
    printf 'device\tlinux\t%s\t%s\t%s\t%s\n' \
      "$2" \
      "$(__xplat__devices__linux__read "$1" "$4")" \
      "$(__xplat__devices__linux__read "$1" "$5")" \
      "$(__xplat__devices__linux__read "$1" "$6")"
  fi
}

: <<'FUN'
Prints 0 when the where text $2 holds for the candidate whose folder is
$1, and 1 when it does not. The last word of the text is what the reader
before it must print, and * there is any text that is not empty.

  __xplat__devices__linux__misses /sys/class/drm/card1-HDMI-A-1 'attribute status connected'  ->  0
FUN
__xplat__devices__linux__misses() {
  __xplat__devices__linux__pair_misses "${2##* }" "$(__xplat__devices__linux__read "$1" "${2% *}")"
}

: <<'FUN'
Prints 0 when the text $2 is what a where text expects, which is $1, and
1 when it is not. An expected * is any text that is not empty.

  __xplat__devices__linux__pair_misses '*' ''  ->  1
FUN
__xplat__devices__linux__pair_misses() {
  case "$1:$2" in
    '*:') printf '%d\n' 1 ;;
    '*:'*) printf '%d\n' 0 ;;
    "$2:$2") printf '%d\n' 0 ;;
    *) printf '%d\n' 1 ;;
  esac
}

: <<'FUN'
Prints what the reader text $2 reads for the candidate whose folder is
$1, and nothing when the text is empty. The text is a reader and its
arguments, with a space between them.

  __xplat__devices__linux__read /sys/class/sound/card1 'attribute id'  ->  Audio
FUN
__xplat__devices__linux__read() {
  __xplat__devices__linux__read__folder="$1"
  set -f
  # shellcheck disable=SC2086  # the text is split into the reader and its arguments on purpose
  set -- $2
  set +f
  case "${1:-}" in
    attribute) __xplat__devices__linux__read_attribute "$__xplat__devices__linux__read__folder" "$2" ;;
    property) shift; __xplat__devices__linux__read_property "$__xplat__devices__linux__read__folder" "$@" ;;
    link) __xplat__devices__linux__read_link "$__xplat__devices__linux__read__folder" "$2" ;;
    child) __xplat__devices__linux__read_child "$__xplat__devices__linux__read__folder" "$2" ;;
    connector) __xplat__devices__linux__read_connector "$__xplat__devices__linux__read__folder" ;;
    edid) __xplat__devices__linux__read_edid "$__xplat__devices__linux__read__folder" ;;
    sound-card-name) __xplat__devices__linux__read_sound_card_name "$__xplat__devices__linux__read__folder" ;;
  esac
}

: <<'FUN'
Prints the text of the file $2 in the folder $1, or nothing when the
folder has no such file.
FUN
__xplat__devices__linux__read_attribute() {
  cat "$1/$2" 2>/dev/null || true
}

: <<'FUN'
Prints the value of the first udev property, among those named after $1,
that the device whose folder is $1 has. A serial that udev writes as
noserial is no value.
FUN
__xplat__devices__linux__read_property() {
  __xplat__devices__linux__read_property__all="$(udevadm info -q property -p "$1" 2>/dev/null || true)"
  shift
  for __xplat__devices__linux__read_property__name in "$@"; do
    printf '%s\n%s' "$__xplat__devices__linux__read_property__all" '' \
      | sed -n "s/^$__xplat__devices__linux__read_property__name=//p"
  done | sed '/^noserial$/d' | sed -n 1p
}

: <<'FUN'
Prints the first name in the folder $2 under /dev that is a link to the
device whose folder under /sys/class is $1, or nothing when no name
there is.
FUN
__xplat__devices__linux__read_link() {
  for __xplat__devices__linux__read_link__name in "$2"*; do
    if [ "$(readlink -f "$__xplat__devices__linux__read_link__name")" = "/dev/${1##*/}" ]; then
      printf '%s%s\n' "$__xplat__devices__linux__read_link__name" ''
      return 0
    fi
  done
}

: <<'FUN'
Prints the first entry of the folder $1 that the pattern $2 matches, or
nothing when none does.
FUN
__xplat__devices__linux__read_child() {
  for __xplat__devices__linux__read_child__entry in "$1"/$2; do
    if [ -e "$__xplat__devices__linux__read_child__entry" ]; then
      printf '%s%s\n' "${__xplat__devices__linux__read_child__entry##*/}" ''
      return 0
    fi
  done
}

: <<'FUN'
Prints the connector of the folder $1, which is named after a graphics
card and a connector.

  __xplat__devices__linux__read_connector /sys/class/drm/card1-HDMI-A-1  ->  HDMI-A-1
FUN
__xplat__devices__linux__read_connector() {
  __xplat__devices__linux__read_connector__name="${1##*/}"
  printf '%s%s\n' "${__xplat__devices__linux__read_connector__name#*-}" ''
}

: <<'FUN'
Prints the name ALSA has for the sound card whose folder under
/sys/class/sound is $1.
FUN
__xplat__devices__linux__read_sound_card_name() {
  sed -n "s/^ *${1##*/card} \[.*\]: .* - //p" /proc/asound/cards 2>/dev/null || true
}

: <<'FUN'
Prints the name a monitor gives itself in the EDID file $1/edid, or
nothing when the file has no name. The name is the text of the descriptor that
begins with the bytes 00 00 00 fc 00, up to its line feed.
FUN
__xplat__devices__linux__read_edid() {
  od -An -v -tx1 "$1/edid" 2>/dev/null \
    | tr -s ' \n' ' ' \
    | sed -n 's/^.* 00 00 00 fc 00 \(\([0-9a-f][0-9a-f] \)\{1,13\}\).*$/\1/p' \
    | sed 's/ 0a.*$/ /' \
    | tr ' ' '\n' \
    | while read -r __xplat__devices__linux__read_edid__byte; do
      if [ -n "$__xplat__devices__linux__read_edid__byte" ]; then
        # shellcheck disable=SC2059  # the format is the byte as an octal escape
        printf "\\$(printf '%o' "0x$__xplat__devices__linux__read_edid__byte")"
      fi
    done
}
