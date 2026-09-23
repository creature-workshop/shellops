# lib/bump/prerelease.sh (fragment)

Prerelease planning: the prerelease a merge lands on, and the ladder it climbs.
dev, alpha, beta and rc rank in that order; meta/promote moves a version one
rung up and off the ladder past rc, a label naming a level above the one the
version targets retargets it to a fresh dev.1 at the higher base, and an ops
git-bump flag names its channel outright.

  __bump__channel_order beta  ->  2
  __bump__channel_at 3        ->  rc

## Private functions

- `__bump__channel_order`
- `__bump__channel_at`
- `__bump__plan_flag_prerelease`
- `__bump__plan_prerelease`
- `__bump__promote_channel`
- `__bump__needs_retarget`
- `__bump__retarget`
- `__bump__reset_to_base`

