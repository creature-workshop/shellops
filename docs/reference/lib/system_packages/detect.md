# lib/system_packages/detect.sh (fragment)

Which distro this shell runs on and which package managers it can reach.
__system_packages__detect_distro settles both on its first call and caches the
answer: it identifies the distro, then keeps the managers actually installed,
the ones that distro prefers first and any other supported manager after them.
It fails when the machine carries none of them.

Every other part of the installer reads the answer from here:
__system_packages__AVAILABLE lists the managers in priority order,
__system_packages__primary is the first of them, and __system_packages__DISTRO
with the OS version and codename describe the machine a repo is set up for.

## Private functions

- `__system_packages__primary`
- `__system_packages__detect_distro`
- `__system_packages__read_distro_id`
- `__system_packages__read_os_release_fields`
- `__system_packages__collect_available`
- `__system_packages__collect_remaining`

## Constants and variables

### `__system_packages__AVAILABLE` (private constant)

The managers found, in priority order, space-separated: POSIX sh has no arrays.

### `__system_packages__DISTRO` (private constant)

The distribution id the machine reports, once detected.

### `__system_packages__DETECTED` (private constant)

Whether detection has run, so it runs once per process.

### `__system_packages__OS_VERSION` (private constant)

The OS version, once detected.

### `__system_packages__OS_CODENAME` (private constant)

The OS codename, once detected.

