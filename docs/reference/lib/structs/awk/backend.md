# lib/structs/awk/backend.sh (fragment)

The awk backend: the structs verbs ops install needs, with no jq behind them.

api.sh picks this backend when jq is absent (or when STRUCTS_BACKEND=awk
forces it), which is what lets ops install run on a machine that has nothing
yet and install jq like any other pinned package. It covers the path and
callback verbs -- the ones whose arguments are data. A verb whose argument is
a jq expression has no meaning without jq and refuses loudly instead.

Two knowing divergences from the jq backend, both formatting: structured
values print compact where jq -r would pretty-print, and object keys keep
insertion order in serialized output (keys are still sorted by @keys).
Values re-parse identically either way.

## Private functions

- `__structs__awk`
- `__structs__require_jq`
- `__structs__awk__query_raw`
- `__structs__awk__query_type`
- `__structs__awk__query_first`
- `__structs__awk__set`
- `__structs__awk__push_at`
- `__structs__awk__push`
- `__structs__awk__is_json`
- `__structs__awk__each`
- `__structs__awk__collect`
- `__structs__awk__let`
- `__structs__awk__unwrap`
- `__structs__awk__scalar`
- `__structs__awk__last`
- `__structs__awk__first`
- `__structs__awk__pop`
- `__structs__awk__shift`
- `__structs__awk__take`
- `__structs__awk__compact`
- `__structs__awk__sum`
- `__structs__awk__intersect`
- `__structs__awk__difference`
- `__structs__awk__concat`
- `__structs__awk__unique`
- `__structs__awk__entries`
- `__structs__awk__keys`
- `__structs__awk__values`
- `__structs__awk__join`
- `__structs__awk__split`
- `__structs__awk__is_valid`
- `__structs__awk__encode_string`
- `__structs__awk__len`

## Constants and variables

### `__structs__PORTED_VERBS` (private constant)

Every verb this backend ports, one name per word. api.sh generates each
public @<verb> from this list as a call to the live backend's
implementation -- __structs_jq__<verb> in api.sh, or __structs_awk__<verb>
here. Porting a verb is exactly: write the two implementations and add its
name here. A name missing from this list means no @<verb> is defined at
all, which fails loudly on first use.

