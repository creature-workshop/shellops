# lib/bump/options.sh (fragment)

The options struct ops git-bump hands plan_bump, read as the questions a plan
asks of it: which release level the flags name, which prerelease channel they
name, whether a release was asked for at all, and whether the run is releasing
the prerelease it starts from.

An absent field reads as the answer "no flag said so", so a flagless run falls
through every one of these to the auto bump.

## Private functions

`__bump_api__is_release_bump`, `__bump_api__is_prerelease_bump`, `__bump_api__is_releasing_prerelease`, `__bump_api__release_type`, `__bump_api__prerelease_type`, `__bump_api__release_requested`

