# lib/fingerprint/_emit.sh (fragment)

Delivering a report's lines: stdout always, FINGERPRINT_OUT additively, so a
step that fingerprints after another adds to the record rather than replacing
it.

## Private functions

- `__fingerprint__emit`
- `__fingerprint__print_line`
- `__fingerprint__append_out`
- `__fingerprint__append_line`

