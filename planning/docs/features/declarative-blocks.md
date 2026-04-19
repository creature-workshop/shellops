# Declarative blocks

## Usage

```ops
install.system = {
  shellcheck: { version: "0.9.0" }
  direnv: {}
}

install = {
  system = {
    lefthook: { version: 0.9.0 pkg: lefthook }
  }
}
```

## Grammar

```
DeclBlock       = DeclName '=' '{' DeclBody '}'
DeclName        = IDENT ('.' IDENT)*
DeclBody        = (DeclEntry | NestedDecl)*
DeclEntry       = DECL_KEY ':' DeclValue
NestedDecl      = IDENT '=' '{' DeclBody '}'
DeclValue       = '{' (DECL_KEY ':' Atom)* '}'
              | '[' IDENT* ']'
              | Atom
DECL_KEY        = [a-zA-Z_][a-zA-Z0-9/_-]*
```

## IR representation

```json
{
  "decl_block.qualified.name": {
    "op": "decl_block.qualified.name",
    "key": "value",
    "needs": ["dep"]
  }
}
```

## Implementation

**Build tier:** Tier 6 — Declarative blocks

| Layer | Responsibility |
|-------|----------------|
| `ast.rs` | `TopLevel::DeclBlock { name, entries }`, `DeclEntry` variants |
| `parser.rs` | `name =` triggers declarative mode; `key: {` is value object; `child = {` is nested namespace; recursive |
| `lower.rs` | Flatten qualified names (`install.system.shellcheck`) into `op` objects |

**Validates:** bats tests for empty entries, nesting, `needs` in decl values, qualified keys.

## Design decisions

- **Declarative keys:** `[a-zA-Z_][a-zA-Z0-9/_-]*` — no dot in keys; dots separate namespaces.

## Caveats

- **Decl tokenizer** (`__compile__tokenize_decl_inner`): keeps `"` in value; `[]` bracket-nested; `{}` not special in the same way as the main ops grammar.
