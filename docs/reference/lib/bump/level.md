# lib/bump/level.sh (fragment)

Which bump level a merge is owed: the level its labels ask for, capped at minor
while the major is still 0, and the level a version's own numbers record as the
target its prerelease works toward. Ranking two levels tells a caller whether
one outranks the other.

  __bump_api__infer_bump_level '["type/feature"]' <1.2.3>     ->  minor
  __bump_api__infer_bump_level '["crit/breaking"]' <0.63.3>   ->  minor
  __bump_api__current_target_level <0.64.0-dev.1>             ->  minor

## Private functions

`__bump_api__infer_bump_level`, `__bump_api__apply_pre10_ceiling`, `__bump_api__current_target_level`, `__bump_api__level_rank`

