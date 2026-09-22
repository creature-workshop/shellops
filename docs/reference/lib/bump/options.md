# lib/bump/options.sh (fragment)

The options struct ops git-bump hands bump__plan_bump, read as the questions a plan
asks of it: which release level the flags name, which prerelease channel they
name, whether a release was asked for at all, and whether the run is releasing
the prerelease it starts from.

An absent field reads as the answer "no flag said so", so a flagless run falls
through every one of these to the auto bump.

## Private functions

- `__bump__is_release_bump`
- `__bump__is_prerelease_bump`
- `__bump__is_releasing_prerelease`
- `__bump__release_type`
- `__bump__prerelease_type`
- `__bump__release_requested`

