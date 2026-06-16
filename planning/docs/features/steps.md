# Steps

## Usage

```ops
@deploy {
  bash.shellcheck()
  @version VERSION = git.bump()
  bash.coverage(
    threshold: 80
  )
}

@install-hooks needs [install.go-install.lefthook] {
  HELLO = bash {
    echo "Hello World!"
  }
  log.info($HELLO)
}
```

A step is a pure call — `path(args)` — with no trailing modifiers. A step's
result is captured by binding it: `@<type> NAME = step()`. Block-level
dependencies are declared on the block (`needs [...]` after the block name),
not on individual steps.

## Grammar

```
Step            = OpPath Invocation
OpPath          = IDENT ('.' IDENT)*
TypedAssign     = '@' DslType ENV_KEY '=' Step
ExportAssign    = ENV_KEY '=' Step
```

(`NeedsClause` / `NeedRef` are block-level dependency clauses shared with
imperative blocks; see [imperative-blocks.md](./imperative-blocks.md).)

## IR Representation

Canonical step shape lives in [pipelines-and-steps](../ir/pipelines-and-steps.md).

Bare step (string):

```json
"qualified.op.name"
```

Captured step with args (`@<type> my_step = qualified.op.name(...)`):

```json
{
  "role": "call",
  "payload": [
    { "role": "target", "payload": "qualified.op.name" },
    { "role": "args", "payload": [
      { "role": "positional", "payload": "arg1" },
      { "role": "positional", "payload": "arg2" },
      { "role": "named", "name": "threshold", "payload": 80 }
    ]},
    { "role": "capture", "payload": "my_step" }
  ]
}
```

The `capture` node comes from the binding, not the step. Block-level `need`
clauses lower onto the enclosing block, not onto each step's `call`.

## Types

Optional DSL type annotation on assignment: `TypedAssign` allows `('@' DslType)? ENV_KEY '=' Step`. `ExportAssign` is untyped `ENV_KEY '=' Step`. Exact type grammar and checking live with the broader type system docs.

## Runtime

- `@out.type field value` — validates and accumulates a named field into the output buffer. Does not return.
- `@result.get [path]` — reads a field from the result buffer. `@result` (no `.get`) returns the full buffer.
- `@return` — returns void (no output).
- `@return.out` — returns the full output buffer (no subshell fork).
- `@throw message` — clears result buffer, sets error context, exits non-zero. Caught by `try`/`catch`.
- `@export` — produces a cross-group value. Writes to `__OPS_EXPORTS[VAR]`, or to a FIFO in parallel branches.

The runtime captures the return value (delivered via `@return.out` or an explicit `@return "$(@result.get path)"`) into `__OPS_OUTPUTS[step]` on success. Binding captures (`@<type> NAME = step()`) read from there. On failure (`@throw`), the error context routes to catch handlers.

## Implementation

### Build tier

- `ast.rs`: `Step` is `path` + `invocation` + `span`; result capture lives on `Binding` (`@<type> NAME = step()`).
- `parser.rs`: a step parses to path + invocation. Multi-line: keep reading while parens are unbalanced.
- `ir.rs`: a step lowers to a `call` node — `target`, optional `args`, `source`. A binding adds a `capture`.
- `lower.rs`: `$VAR` in a block-level `needs` → `{"var": "VAR"}` inside the block's dependency decorator.

### Behavioral reference

- Step tokenizer (`__compile__tokenize_step`): strips `"` from value; `[](){}` → separate tokens; space/tab splits.
- Reserved keys skipped in arg formatting: `needs`, `postinstall`, `export`, `if`, `then`, `elif`, `else`, `var`, `equals`, `name`, `try`, `catch`, `finally`, `with`, `do`, `parallel_all`, `parallel_any`, `each`, `as`, `in`, `op`, and any `_`-prefixed key.

### Validation

Bats tests for bare steps, captured steps, and multiline invocations.

## Design Decisions

- **Captures** bind a step to a name with `@<type> NAME = step()` — the name-first form. They are immutable: rebinding a name in the same scope is a compile error. Block-scoped: captures inside `if` / `try` / `match` / `with` do not survive their enclosing block. The `@step` handle type covers named/drillable/guarded steps; see [step-results.md](step-results.md) §2.
- **`export`** is cross-group value sharing via `needs [$VAR]`.
- **Inline Bash:** `bash { ... }` is an imperative-block-style op for inline shell. Stdout is the return value when assigned: `OK = bash { command }`. Non-zero exit is a failure. Unlike `.op.sh` files, `echo` and `return` are allowed in inline bash — it's the escape hatch where normal bash semantics apply. `@out.type`, `@return.out`, `@throw`, and type constructors are not available in inline bash blocks.

### Data flow layers

- **env** — file surface, `$UPPER_CASE`
- **export** — cross-group, `$UPPER_CASE` via `needs`
- **capture** — within group, `$lower.key.path` via `@<type> NAME = step()`

## Caveats

- Capture scoping and interaction with control-flow blocks must stay consistent with the rules above.

## Open questions

- **Parallel captures** (settled): disallowed outside the `parallel` call. Captures are only valid on individual steps, not on the parallel group itself.
