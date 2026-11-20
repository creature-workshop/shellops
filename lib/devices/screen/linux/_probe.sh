#!/bin/sh

: <<'FRAGMENT'
Prints one record for every screen GNOME shows the desktop on, on the
machine it runs on, the primary screen first. It is plain sh and needs
gdbus, and nothing of shellops, so that it runs on any machine a shell
reaches. It prints nothing on a machine whose user has no GNOME session.

A record is a line with the name GNOME has for the screen's connector,
then the vendor and the product its monitor reports, a tab between them:

  screen	HDMI-1	EXA Example Monitor
FRAGMENT

: <<'PUB_FUN'
Prints a record for every screen, the primary one first.
PUB_FUN
devices__screen__linux__probe() {
  __devices__screen__linux__monitors \
    | sed "s/^.*, \([a-z]*\), \[('\([^']*\)', '\([^']*\)', '\([^']*\)'.*$/\1|\2|\3 \4/" \
    | sort -r -s -t '|' -k 1,1 \
    | while IFS='|' read -r ____devices__screen__linux__probe__primary ____devices__screen__linux__probe__connector ____devices__screen__linux__probe__model; do
      printf 'screen\t%s\t%s\n' "$____devices__screen__linux__probe__connector" "$____devices__screen__linux__probe__model"
    done
}

: <<'FUN'
Prints one line for every monitor GNOME shows the desktop on, as GNOME's
display configuration prints it: its position, its scale, whether it is
the primary one, and its connector, vendor, product and serial number.
Prints nothing when GNOME does not answer.

  (0, 0, 2.0, uint32 0, true, [('eDP-1', 'EXA', 'Example Panel', '0x00000000')
FUN
__devices__screen__linux__monitors() {
  gdbus call \
    --session \
    --dest org.gnome.Mutter.DisplayConfig \
    --object-path /org/gnome/Mutter/DisplayConfig \
    --method org.gnome.Mutter.DisplayConfig.GetCurrentState \
    2>/dev/null \
    | grep -Eo "\(-?[0-9]+, -?[0-9]+, [0-9.]+, (uint32 )?[0-9]+, (true|false), \[\('[^']*', '[^']*', '[^']*', '[^']*'\)" \
    || true
}
