# lib/bump/release.sh (fragment)

Cutting a stable release: the clean version a promotion or the stable channel
lands on, and the confidence gate a release from a prerelease clears first.

One module because the gate exists for this version and no other -- a plan that
stays on a prerelease channel never consults it.

## Public functions

### `bump__check_release_safety`

Checks whether releasing from the current prerelease channel is below the
confidence gate. Emits a warning to stderr, or returns non-zero in strict mode.

  bump__check_release_safety "$current_version" "$options"

Options JSON fields:
  .confidence_gate  - override SHELLOPS_CONFIDENCE_GATE (default: beta)
  .strict_release   - "true" to treat below-gate releases as errors

## Private functions

- `__bump__plan_release`

