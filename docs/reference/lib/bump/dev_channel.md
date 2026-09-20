# lib/bump/dev_channel.sh (fragment)

Dev channel resolution: the channel manifest.json declares a merge carrying no
channel label defaults to, whether a merge from a clean version opens a dev
series there, and the version that series starts at.

  default_channel                                    ->  dev
  __bump_api__opens_dev_series '["type/fix"]' stable  ->  false
  __bump_api__plan_dev <0.63.3> patch                 ->  <0.63.4-dev.1>

## Public functions

### `default_channel`

Prints the channel a merge carrying no channel label plans on a clean
version, as manifest.json's default-channel declares it: dev or stable, and
dev when the manifest is silent, a repository with no manifest included. A
manifest that is present has to read; any other value fails.

## Private functions

`__bump_api__check_channel`, `__bump_api__opens_dev_series`, `__bump_api__plan_dev`

