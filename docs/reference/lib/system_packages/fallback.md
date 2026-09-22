# lib/system_packages/fallback.sh (fragment)

Which manager a package is installed from when the preferred one does not carry
it. system_packages__install calls __system_packages__find_manager_for, which
takes the first available manager carrying the package, in the priority order
detection settled on. Where that is not the preferred manager, it warns and
asks the person at the terminal to confirm the fallback; with nobody there to
answer it declines rather than install from somewhere unasked.

A manager that cannot answer whether it carries the package stops the search,
so a wedged index reads as the failure it is rather than sending the caller
away with "not found in any available package manager".

## Private functions

- `__system_packages__find_manager_for`
- `__system_packages__confirm_fallback`

