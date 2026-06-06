# Registry Contract

The **registry** is the op/type contract the engine reads via `--registry`. The
bash op interpreter's `load_ops`/`interpreter_load_type` discover ops and types from `.op.sh`
files (see [bash_api.md](./bash_api.md) and [stdlib-modules.md](./stdlib-modules.md))
and serialize this JSON; the engine consumes it read-only to resolve and
type-check `.ops` call targets. It is the sibling of the [IR schema](./ir_schema.md):
IR is the lowered program, the registry is the surface that program calls into.

## Shape

Top level is three keys:

```json
{ "ops": { ... }, "primitives": [ ... ], "types": { ... } }
```

### `ops`

Keyed by fully-qualified op name (path-derived: `git.current-branch`, `log.info`,
`condition.eq`). Each entry:

| Field | Type | Present | Meaning |
| --- | --- | --- | --- |
| `params` | object | always | declared inputs, `name → descriptor` |
| `returns` | object | always | declared outputs, `name → descriptor` |
| `contract` | object | always | which inner contract fns exist |
| `infix` | `true` | infix ops | op is usable as a binary operator |
| `precedence` | int | infix ops | binding precedence (`or` 1 < `and` 2 < comparison 3) |
| `symbol` | string | infix ops | operator token, e.g. `"=="` |

`params`/`returns` are always objects (possibly empty) rather than omitted, so a
consumer can always ask "does op X take param Y?". A **descriptor** is:

```json
{ "type": "<type>", "array": true, "optional": true }
```

`array`/`optional` appear only when set (`string[]`, `string?`, `string[]?`).
`type` is a bare primitive name or a module-type dotted FQN.

`contract` keys are the present inner functions as booleans, hyphens mapped to
underscores: `{ "do": true, "undo": true, "is_done": true }`.

### `primitives`

The global, bare-name type set — `@type` declarations in `builtins/`, always in
scope and never imported (see [stdlib-modules.md](./stdlib-modules.md)):

```json
["bool", "float", "int", "object", "port", "secret", "semver", "string"]
```

### `types`

Module-defined types, keyed by module-scoped dotted FQN (e.g. `cloud.datacenter`).
The value is `{}`, or `{ "default": true }` when the type declares a `@default`.
Empty when a program references no module types — the basic fixture is all primitives.

## Basic fixture

[`test/fixtures/engine/registry.basic.json`](../../test/fixtures/engine/registry.basic.json)
is scoped to exactly the ops [basic.ops](../../test/fixtures/engine/basic.ops)
targets: `git.current-branch`, `log.info`, and `condition.eq` (the `==` infix the
`if`-branch resolves). The basic fixture exercises a typed env entry, a typed assign from
a call (`@string BRANCH = git.current-branch()`), the `==` comparison branch, and
plain calls. This is the engine Track A smoke-test input.

It is produced **verbatim** by the interpreter's `interpreter_dump_registry_json`
(`interpreter/api.sh`); regenerate it with
[`regenerate-registry.sh`](../../test/fixtures/engine/regenerate-registry.sh) and
never hand-edit it. `test/interpreter.bats` asserts a fresh capture is
byte-identical to the committed file, so the fixture is a CI-enforced snapshot
that guards against registry drift. The serializer emits only the basic-minimal
subset above; the schema widens with the op surface.
