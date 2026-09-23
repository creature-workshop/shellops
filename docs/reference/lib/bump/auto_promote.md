# lib/bump/auto_promote.sh (fragment)

Auto-promotion resolution: the last rung manifest.json lets the release
pipeline mint by itself (ADR 000033), and whether the hop to a given rung is
the pipeline's rather than a person's.

  bump__auto_promote_until          ->  rc
  bump__rung_is_automatic beta      ->  true
  bump__rung_is_automatic stable    ->  false

## Public functions

### `bump__auto_promote_until`

Prints the last rung the release pipeline mints by itself, as manifest.json's
auto-promote-until declares it: a rung, dev to stable, or false when every hop
is a merge request a person approves. stable when the manifest is silent or a
repository carries none, so every rung is the pipeline's. Any other value
fails.

  <auto-promote-until: rc>  bump__auto_promote_until  ->  rc
  <no manifest>             bump__auto_promote_until  ->  stable

### `bump__rung_is_automatic`

Prints true when the hop to rung $1 is the pipeline's: a rung the ladder ranks
at or below the one auto-promote-until names. Prints false above that rung,
where the hop is a merge request a person approves, false for every rung when
the key is false, and false for a word the ladder does not rank.

  <auto-promote-until: rc>     bump__rung_is_automatic beta    ->  true
  <auto-promote-until: rc>     bump__rung_is_automatic stable  ->  false
  <auto-promote-until: false>  bump__rung_is_automatic alpha   ->  false

## Private functions

- `__bump__check_auto_promote_until`
- `__bump__rung_order`

## Constants and variables

### `__bump__NO_AUTO_PROMOTION` (private constant)

The word a repository writes to hand no hop to the pipeline.

### `__bump__STABLE` (private constant)

The rung above rc, the versions library's word for a clean version.

### `__bump__STABLE_ORDER` (private constant)

Where stable stands above the four prerelease rungs the channel order ranks.

