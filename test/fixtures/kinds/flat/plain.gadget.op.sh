#!/bin/sh

:<<'DOC'
A plugin that spells its methods as the plain functions a load makes, so
kinds__scan_flat finds and loads it with nothing re-homed.
DOC
@gadget.plain() {
  plain_summary() {
    printf 'A plain gadget.\n'
  }

  plain_run() {
    printf 'ran %s\n' "$#"
  }
}
