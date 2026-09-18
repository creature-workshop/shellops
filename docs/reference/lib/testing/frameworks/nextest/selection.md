# lib/testing/frameworks/nextest/selection.sh (module)

Narrowing a nextest run to the packages cargo's selection picked: the whole
workspace is still built, and only the run is filtered. Shared with every
runner that drives its tests through nextest.

## Private functions

`__nextest__package_term`, `__nextest__filterset`, `__nextest__selection_args`

