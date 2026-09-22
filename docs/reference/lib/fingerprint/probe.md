# lib/fingerprint/probe.sh (fragment)

Reading one variable as it stands: whether it is set, its value, and what
a line may carry of it -- the digest, the shown prefix, and the scheme.

## Public functions

### `fingerprint__var_is_set`

Prints whether <name> is set, an empty value included.

### `fingerprint__var_value`

Prints the value of <name>, or nothing when it is unset.

### `fingerprint__digest`

Prints the first twelve hex digits of the sha256 of <value> -- enough to match
one copy of a secret against another, far too little to walk back.

### `fingerprint__value_shown`

Prints as much of the non-secret <value> as a line carries: its leading
characters, with each run of whitespace standing as one _ so that one input
stays one line and one field. The line's length field is what says whether
anything was left off.

### `fingerprint__scheme`

Prints the scheme prefix of <value>: its leading run up to and including the
first delimiter, or "none" when its opening characters hold no delimiter.

A token scheme is conventionally an unsecret prefix ending in a delimiter, so
reading the delimiter off the value keeps this ignorant of which schemes exist
and how each one is spelled.

## Private functions

- `__fingerprint__var_is_exported`
- `__fingerprint__delimited_prefix`
- `__fingerprint__winner`
- `__fingerprint__name_has_value`

## Constants and variables

### `__fingerprint__SCHEME_WINDOW` (private constant)

How much of a value may be read for its scheme. A value carrying no scheme at
all gives away no more than this.

### `__fingerprint__VALUE_WINDOW` (private constant)

How much of a non-secret value a line carries. Long enough for the settings
this reports, short enough to leave the line readable.

