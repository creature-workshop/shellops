# lib/fingerprint/declare.sh (fragment)

The declaration surface: a module states the inputs it reads, and the chain
and default each one resolves through.

## Public functions

### `fingerprint__secret`

Declares one secret this module reads, as the chain of variable names it falls
back through in preference order. A lone name is a chain of one.

A declaration states a fact about the module holding it, so it belongs beside
that module's imports and carries no default: a literal default for a secret is
either useless or a leak, and the value comes from the environment.

Usage: fingerprint__secret FORGE_PR_TOKEN CI_JOB_TOKEN

### `fingerprint__input`

Declares one non-secret input this module reads, as the chain of variable names
it falls back through in preference order, the first optionally carrying the
default its reader uses when nothing supplies a value. That default is bound on
the first name when no name in the chain supplies a value, so later readers
see it. Binding runs even when reporting is off: owning the variable is not a
reporting concern.

Its value is reported rather than digested: an input that may appear in a job
log says more as itself than as a hash of itself. Declaring one is therefore an
assertion that it holds nothing a log must not carry -- what the DSL says by
typing an env entry @string rather than @secret.

Usage: fingerprint__input SHELLOPS_FORGE=gitlab

## Private functions

- `__fingerprint__bind_default`
- `__fingerprint__declare`

