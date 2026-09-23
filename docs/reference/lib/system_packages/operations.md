# lib/system_packages/operations.sh (fragment)

Runs one manager's own commands over one package: whether that manager carries
the package, whether it offers a given version, and the install itself. A
manager that cannot answer at all -- a wedged index, a lock it never got --
fails rather than answering "no such package" or "no such version", so an
infrastructure fault is never reported as something the repositories do not
carry, and the install stops instead of quietly taking the latest.

An install pins the version where the manager can pin one; where it cannot, or
where the pinned version is not on offer, it warns and takes the latest, so a
pin never costs the caller the install.

The package indexes are refreshed once per shell, ahead of the first install.
Anything that leaves them stale clears __system_packages__INDEXES_REFRESHED,
which puts the next install back in front of a refresh.

## Private functions

- `__system_packages__refresh_indexes`
- `__system_packages__package_exists`
- `__system_packages__says_missing`
- `__system_packages__run_install`
- `__system_packages__version_available`
- `__system_packages__listing_offers`

