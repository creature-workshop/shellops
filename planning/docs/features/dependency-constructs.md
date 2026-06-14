# Dependency constructs (`needs` / `has`)

## Usage

```ops
main @setup {
  needs [install] then {
    install-hooks()
  } catch error {
    log.error("Error installing dependencies:" $error)
  }
}

@try-setup {
  has [install] then {
    install-hooks()
  } missing dependencies {
    log.error("Missing dependencies:" $dependencies)
  }
}
```

## Grammar

```
NeedsThenBlock  = 'needs' '[' NeedRef* ']' 'then' '{' Statement* '}'
                  ('catch' IDENT '{' Statement* '}')?

HasBlock        = 'has' '[' NeedRef* ']' 'then' '{' Statement* '}'
                  ('missing' IDENT '{' Statement* '}')?

NeedRef         = '$' IDENT | '@' IDENT | IDENT
```

## IR representation

Canonical dependency graph and safety semantics live in [dependency-and-safety](../ir/dependency-and-safety.md).

```json
// needs-then (optional catch for dependency failures)
{
  "role": "branch",
  "payload": [
    {
      "role": "case",
      "payload": [
        { "role": "need", "payload": [
          { "role": "pipeline", "payload": "install" },
          { "role": "pipeline", "payload": "configure" }
        ]},
        ...
      ]
    },
    {
      "role": "case",
      "payload": [
        { "role": "when", "payload": [{ "role": "failure", "payload": "previous" }] },
        { "role": "error", "payload": "error" },
        ...
      ]
    }
  ]
}

// has/missing (non-failing dependency check)
{
  "role": "branch",
  "payload": [
    {
      "role": "case",
      "payload": [
        { "role": "when", "payload": [{ "role": "dependency-present", "payload": [
          { "role": "pipeline", "payload": "install" }
        ]}]},
        ...
      ]
    },
    {
      "role": "case",
      "payload": [
        { "role": "when", "payload": [{ "role": "dependency-missing", "payload": [
          { "role": "pipeline", "payload": "install" }
        ]}]},
        { "role": "missing-dependencies", "payload": "dependencies" },
        ...
      ]
    }
  ]
}
```

## Types

- **`has` / `missing`:** `dependencies` binds to a list of objects: `[{ "name": "dep_name" }, …]`. Starting with a single `name` property is forward-compatible; new fields can be added without a breaking shape change.

## Implementation

**Build tier:** Tier 11 — needs-then / block ops

| Layer | Responsibility |
|-------|----------------|
| `registry.rs` | Deserialize `__ops_registry` JSON |
| `ast.rs` | `Statement::NeedsThen`, `Statement::BlockOp` |
| `parser.rs` | `needs […] then {`. Registry check for `dsl_block` → `op { body }` |
| `lower.rs` | Needs-then → dedicated IR form; has-block → dedicated IR form |
| `main.rs` | Wire `--registry` flag |

**Validates:** bats tests for `parallel.all` / `parallel.any`, needs-then desugaring, registry-driven block detection.

## Design decisions

- **Needs-then desugaring:** dedicated IR form, not per-step injection. Per-step injection loses block structure, makes `catch` placement awkward, and redundantly checks deps on every step.
- **Needs-then + `catch`:** `catch` handles dependency failures (e.g. install itself failing). Body errors use `try` / `catch` inside the `then` block. Mirrors `has` / `missing`: needs-then-catch is fatal dependency handling; has-missing is optional when deps are absent.

## Caveats

- **Commas in `needs […] then {`:** commas are not stripped in bash. Rust standardizes: commas are optional, whitespace-equivalent separators.

## Forward design

- **The pipeline header as a signature.** Dependencies and parameters are slated
  to be *declared* in the header and enforced (used-but-undeclared = error), across
  two axes each with a required/optional keyword: ordering `needs` (hard) / `wants`
  (soft) over `@pipeline` referents, and parameters `requires` (required) /
  `supports` (optional) over `$value` referents. A sigil-per-axis rule (`$` only in
  `requires`/`supports`, `@` only in `needs`/`wants`) makes the near-synonyms
  unambiguous. See [step-results.md](step-results.md) §8. Provisional; soft-ordering
  `wants` still to be validated against real use (it overlaps with `has`).

- **`needs … then { } catch { }` is slated to retire.** Declarative `needs`/`wants`
  (header + step-modifier) covers ordering; the inline await-and-recover case the
  statement form served is rare in operations and falls to a capture + `catch`
  guard. Cutting it leaves `catch` with one consistent meaning (handle the failure
  of the preceding `try` block or capture). See [step-results.md](step-results.md) §5.

## Open questions

None recorded for this feature.
