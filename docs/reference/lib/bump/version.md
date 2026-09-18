# lib/bump/version.sh (fragment)

What a plan does to the version struct lib/versions/api.sh parses for it: bump
it at a level, drop its prerelease suffix, and print the version string it
stands for.

Its own module because every planner beside it is built from these three moves
and none of them owns one.

  __bump_api__apply_bump <0.63.3> minor      ->  <0.64.0>
  __bump_api__format_version <0.64.0-dev.1>  ->  0.64.0-dev.1

## Private functions

`__bump_api__apply_bump`, `__bump_api__clear_prerelease`, `__bump_api__format_version`

